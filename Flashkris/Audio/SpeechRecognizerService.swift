import AVFoundation
import Foundation
import OSLog
import Speech
import Synchronization
import FlashkrisCore

/// On-device SFSpeechRecognizer wrapper that ONLY activates the microphone during an explicit listen window.
@MainActor
final class SpeechRecognizerService: SpeechRecognizing {
    private static let logger = Logger(subsystem: "com.natanaelcvr.flashkris", category: "SpeechRecognizer")

    private struct LevelThrottleState {
        var lastEmitUptimeNs: UInt64 = 0
        var lastLevel: Float = -1
    }

    private let recognizer: SFSpeechRecognizer? = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private let parser = VoiceCommandParser()

    private(set) var lastUnavailableReason: String?

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var timeoutTask: Task<Void, Never>?
    private var activeContinuation: CheckedContinuation<SpeechListenResult, Never>?
    private var listenGeneration: Int = 0

    var diagnosticSummary: String {
        guard let recognizer else {
            return "en-US recognizer unavailable"
        }
        let available = recognizer.isAvailable ? "Available" : "Unavailable"
        let onDevice = recognizer.supportsOnDeviceRecognition ? "On-device" : "Server fallback"
        return "en-US · \(available) · \(onDevice)"
    }

    func requestPermissions() async -> Bool {
        let speechStatus = await Self.requestSpeechAuthorizationStatus()
        let micOK = await AVAudioApplication.requestRecordPermission()
        if speechStatus != .authorized {
            lastUnavailableReason = "Speech recognition permission not granted (\(speechStatus.rawValue))."
            Self.logger.warning("Speech permission denied/restricted: \(speechStatus.rawValue, privacy: .public)")
            return false
        }
        if !micOK {
            lastUnavailableReason = "Microphone permission denied."
            Self.logger.warning("Microphone permission denied")
            return false
        }
        lastUnavailableReason = nil
        return true
    }

    /// Runs outside `@MainActor` because TCC invokes the completion callback on a background XPC queue.
    nonisolated private static func requestSpeechAuthorizationStatus() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    /// Installs the audio tap from a `nonisolated` context so CoreAudio's realtime render thread
    /// never triggers a Swift 6 `@MainActor` executor assertion, throttling UI level updates to ~11 Hz.
    nonisolated private static func installAudioTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest,
        onLevel: (@Sendable (Float) -> Void)?
    ) {
        let throttle = Mutex(LevelThrottleState())
        let minIntervalNs: UInt64 = 90_000_000 // ~11 Hz
        let minDelta: Float = 0.04

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            guard let onLevel else { return }
            let level = Self.normalizedRMSLevel(from: buffer)
            let nowNs = DispatchTime.now().uptimeNanoseconds
            let shouldEmit = throttle.withLock { state -> Bool in
                let elapsed = nowNs &- state.lastEmitUptimeNs
                guard elapsed >= minIntervalNs else { return false }
                guard abs(level - state.lastLevel) >= minDelta || (level == 0 && state.lastLevel != 0) else {
                    return false
                }
                state.lastEmitUptimeNs = nowNs
                state.lastLevel = level
                return true
            }
            if shouldEmit {
                onLevel(level)
            }
        }
    }

    nonisolated private static func normalizedRMSLevel(from buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }
        var sumSquares: Float = 0
        for i in 0..<frameCount {
            let sample = channelData[i]
            sumSquares += sample * sample
        }
        let rms = sqrt(sumSquares / Float(frameCount))
        // Convert to normalized 0...1 range around typical speech (-50 dB to -5 dB)
        let db = 20 * log10(max(rms, 0.000_01))
        let normalized = (db + 50) / 45
        return min(max(normalized, 0), 1)
    }

    /// Starts the speech recognition task from a `nonisolated` context so Speech framework callbacks
    /// running on background queues safely forward primitive values to `@MainActor`.
    nonisolated private static func startRecognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onEvent: @escaping @Sendable (_ transcript: String?, _ isFinal: Bool, _ errorCode: Int?, _ errorDescription: String?) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let nsError = error as NSError?
            onEvent(transcript, isFinal, nsError?.code, nsError?.localizedDescription)
        }
    }

    /// Listens for a single valid VoiceCommand for up to `timeoutSeconds` (default 8s).
    /// Immediately stops the microphone as soon as a command is matched or timeout fires.
    func listenOnce(
        mode: VoiceListenMode,
        timeoutSeconds: Double = 8.0,
        onTranscriptUpdate: (@MainActor @Sendable (String) -> Void)? = nil,
        onAudioLevelUpdate: (@MainActor @Sendable (Float) -> Void)? = nil
    ) async -> SpeechListenResult {
        cancel()

        guard let recognizer else {
            lastUnavailableReason = "English (en-US) speech recognizer not available."
            Self.logger.error("SFSpeechRecognizer(en-US) is nil")
            return .unavailable
        }
        guard recognizer.isAvailable else {
            lastUnavailableReason = "Apple Speech Recognition is currently unavailable (common on Simulator without Siri/Dictation)."
            Self.logger.warning("SFSpeechRecognizer isAvailable == false")
            return .unavailable
        }

        lastUnavailableReason = nil
        listenGeneration &+= 1
        let generation = listenGeneration

        let levelHandler: (@Sendable (Float) -> Void)?
        if let onAudioLevelUpdate {
            levelHandler = { [weak self] level in
                Task { @MainActor [weak self] in
                    guard let self, self.listenGeneration == generation, self.activeContinuation != nil else {
                        return
                    }
                    onAudioLevelUpdate(level)
                }
            }
        } else {
            levelHandler = nil
        }

        return await withCheckedContinuation { continuation in
            self.activeContinuation = continuation

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = VoiceCommandParser.contextualStrings
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            self.recognitionRequest = request

            let inputNode = self.audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.channelCount > 0, recordingFormat.sampleRate > 0 else {
                self.lastUnavailableReason = "No microphone input detected (check Simulator I/O › Audio Input)."
                Self.logger.error("Invalid input format: channels=\(recordingFormat.channelCount) rate=\(recordingFormat.sampleRate)")
                self.finish(with: .unavailable)
                return
            }

            Self.installAudioTap(on: inputNode, format: recordingFormat, request: request, onLevel: levelHandler)

            self.audioEngine.prepare()
            do {
                try self.audioEngine.start()
                Self.logger.info("Listening started (\(recordingFormat.sampleRate, privacy: .public) Hz, onDevice=\(recognizer.supportsOnDeviceRecognition, privacy: .public))")
            } catch {
                self.lastUnavailableReason = "Audio engine failed to start: \(error.localizedDescription)"
                Self.logger.error("AVAudioEngine start error: \(error.localizedDescription, privacy: .public)")
                self.finish(with: .unavailable)
                return
            }

            self.timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                guard !Task.isCancelled, let self, self.listenGeneration == generation else { return }
                self.finish(with: .timedOut)
            }

            let parser = self.parser
            self.recognitionTask = Self.startRecognitionTask(recognizer: recognizer, request: request) { [weak self] transcript, isFinal, errorCode, errorDescription in
                Task { @MainActor [weak self] in
                    guard let self, self.listenGeneration == generation, self.activeContinuation != nil else { return }
                    if let transcript {
                        onTranscriptUpdate?(transcript)
                        if let command = parser.parse(transcript: transcript, mode: mode) {
                            Self.logger.info("Recognized command from transcript")
                            self.finish(with: .command(command, transcript: transcript))
                            return
                        }
                    }
                    if let errorCode {
                        // 1110 = No speech detected, 203 = Retry/empty speech -> normal silence timeout
                        if errorCode == 1110 || errorCode == 203 {
                            self.finish(with: .timedOut)
                        } else {
                            let detail = errorDescription ?? "Error code \(errorCode)"
                            self.lastUnavailableReason = "Speech recognition error (\(errorCode)): \(detail)"
                            Self.logger.error("Speech recognition failed (\(errorCode)): \(detail, privacy: .public)")
                            self.finish(with: .unavailable)
                        }
                        return
                    }
                    if isFinal {
                        self.finish(with: .timedOut)
                    }
                }
            }
        }
    }

    func cancel() {
        finish(with: .cancelled)
    }

    private func finish(with result: SpeechListenResult) {
        listenGeneration &+= 1
        timeoutTask?.cancel()
        timeoutTask = nil

        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)

        recognitionRequest?.endAudio()
        recognitionRequest = nil

        recognitionTask?.cancel()
        recognitionTask = nil

        let cont = activeContinuation
        activeContinuation = nil
        cont?.resume(returning: result)
    }
}
