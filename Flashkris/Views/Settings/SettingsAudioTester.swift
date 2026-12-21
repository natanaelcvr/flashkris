import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class SettingsAudioTester {
    private(set) var installedQualityVoices: [AVSpeechSynthesisVoice] = []
    private(set) var isPreviewingVoice = false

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
}
