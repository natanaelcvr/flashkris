import AVFoundation
import Foundation
import Speech
import FlashkrisCore

enum SpeechListenResult: Sendable, Equatable {
    case command(VoiceCommand, transcript: String)
    case timedOut
    case cancelled
}

/// On-device SFSpeechRecognizer wrapper that ONLY activates the microphone during an explicit listen window.
@MainActor
final class SpeechRecognizerService {
    private let recognizer: SFSpeechRecognizer? = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private let parser = VoiceCommandParser()

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var timeoutTask: Task<Void, Never>?
    private var activeContinuation: CheckedContinuation<SpeechListenResult, Never>?

    func requestPermissions() async -> Bool {
        let speechOK = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        let micOK = await AVAudioApplication.requestRecordPermission()
        return speechOK && micOK
    }

    /// Listens for a single valid VoiceCommand for up to `timeoutSeconds` (default 8s).
    /// Immediately stops the microphone as soon as a command is matched or timeout fires.
    func listenOnce(
        allowedLetters: Set<ChoiceLetter>,
        timeoutSeconds: Double = 8.0,
        onTranscriptUpdate: (@MainActor (String) -> Void)? = nil
    ) async -> SpeechListenResult {
        cancel()

        guard let recognizer, recognizer.isAvailable else {
            return .cancelled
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
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
            }

            self.audioEngine.prepare()
            do {
                try self.audioEngine.start()
            } catch {
                self.finish(with: .cancelled)
                return
            }

            self.timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                guard !Task.isCancelled else { return }
                self?.finish(with: .timedOut)
            }

            let parser = self.parser
            self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let transcript = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let hadError = error != nil

                Task { @MainActor [weak self] in
                    guard let self, self.activeContinuation != nil else { return }
                    if let transcript {
                        onTranscriptUpdate?(transcript)
                        if let command = parser.parse(transcript: transcript, allowedLetters: allowedLetters) {
                            self.finish(with: .command(command, transcript: transcript))
                            return
                        }
                    }
                    if isFinal || hadError {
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
