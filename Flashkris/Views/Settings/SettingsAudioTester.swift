import AVFoundation
import Foundation
import Observation
import FlashkrisCore

@MainActor
@Observable
final class SettingsAudioTester {
    private(set) var installedQualityVoices: [AVSpeechSynthesisVoice] = []
    private(set) var isPreviewingVoice = false

    #if DEBUG
    private(set) var isTestingMic = false
    private(set) var micTestLevel: Float = 0
    private(set) var micTestTranscript: String = ""
    private(set) var micTestResult: String?
    @ObservationIgnored private let debugRecognizer = SpeechRecognizerService()
    @ObservationIgnored private var micTestTask: Task<Void, Never>?
    @ObservationIgnored private var micTestGeneration: Int = 0

    var recognizerDiagnosticSummary: String {
        debugRecognizer.diagnosticSummary
    }
    #endif

    @ObservationIgnored private let previewSynthesizer = SpeechSynthesizerService()
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var previewGeneration: Int = 0

    func refreshInstalledVoices() {
        installedQualityVoices = SpeechSynthesizerService.installedEnhancedAndPremiumEnglishVoices()
    }

    func toggleVoicePreview(rate: Float, voiceIdentifier: String?) {
        if isPreviewingVoice {
            stopVoicePreview()
            return
        }

        previewGeneration &+= 1
        let generation = previewGeneration
        isPreviewingVoice = true

        previewTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await AudioSessionActor.shared.activate(
                category: .playback,
                mode: .spokenAudio,
                options: [.duckOthers]
            )
            defer {
                if self.previewGeneration == generation {
                    Task { await AudioSessionActor.shared.deactivate() }
                    self.isPreviewingVoice = false
                    self.previewTask = nil
                }
            }
            let sample = "A 68-year-old man presents with palpitations. Choice A, Metoprolol. Choice B, Adenosine."
            await previewSynthesizer.speak(sample, rate: rate, voiceIdentifier: voiceIdentifier)
        }
    }

    func stopVoicePreview() {
        guard isPreviewingVoice || previewTask != nil else { return }
        previewGeneration &+= 1
        previewTask?.cancel()
        previewTask = nil
        previewSynthesizer.stop()
        Task { await AudioSessionActor.shared.deactivate() }
        isPreviewingVoice = false
    }

    #if DEBUG
    func toggleMicTest() {
        if isTestingMic {
            stopMicTest()
            return
        }
        stopVoicePreview()
        micTestGeneration &+= 1
        let generation = micTestGeneration
        isTestingMic = true
        micTestLevel = 0
        micTestTranscript = ""
        micTestResult = "Listening for 8 seconds… say a letter (A–F) or command."

        micTestTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.micTestGeneration == generation {
                    self.micTestLevel = 0
                    self.isTestingMic = false
                    self.micTestTask = nil
                    Task { await AudioSessionActor.shared.deactivate() }
                }
            }

            let granted = await debugRecognizer.requestPermissions()
            guard granted, !Task.isCancelled else {
                micTestResult = debugRecognizer.lastUnavailableReason ?? "Microphone or speech permission denied."
                return
            }

            do {
                try await AudioSessionActor.shared.activate(
                    category: .playAndRecord,
                    mode: .spokenAudio,
                    options: [.allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker]
                )
            } catch {
                micTestResult = "AVAudioSession error: \(error.localizedDescription)"
                return
            }

            let result = await debugRecognizer.listenOnce(
                mode: .mcq(allowedLetters: Set(ChoiceLetter.allCases)),
                timeoutSeconds: 8.0,
                onTranscriptUpdate: { [weak self] transcript in
                    self?.micTestTranscript = transcript
                },
                onAudioLevelUpdate: { [weak self] level in
                    self?.micTestLevel = level
                }
            )

            switch result {
            case .command(let command, let transcript):
                micTestTranscript = transcript
                micTestResult = "Matched command: \(String(describing: command))"
            case .timedOut:
                micTestResult = micTestTranscript.isEmpty
                    ? "Timed out — no speech recognized (check Simulator I/O › Audio Input)."
                    : "Timed out — heard \"\(micTestTranscript)\" (not a command)."
            case .cancelled:
                micTestResult = "Microphone test stopped."
            case .unavailable:
                micTestResult = debugRecognizer.lastUnavailableReason ?? "Speech recognition unavailable on this device/simulator."
            }
        }
    }

    func stopMicTest() {
        guard isTestingMic || micTestTask != nil else { return }
        micTestGeneration &+= 1
        micTestTask?.cancel()
        micTestTask = nil
        debugRecognizer.cancel()
        Task { await AudioSessionActor.shared.deactivate() }
        micTestLevel = 0
        isTestingMic = false
    }
    #endif
}
