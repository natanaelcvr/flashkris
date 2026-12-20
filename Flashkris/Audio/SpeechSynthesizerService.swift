import AVFoundation
import Foundation

/// Async wrapper around native AVSpeechSynthesizer preferring English Premium / Enhanced voices.
@MainActor
final class SpeechSynthesizerService: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var activeContinuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    static func bestEnglishVoice(preferredIdentifier: String? = nil) -> AVSpeechSynthesisVoice? {
        if let preferredIdentifier, let explicit = AVSpeechSynthesisVoice(identifier: preferredIdentifier) {
            return explicit
        }
        let englishVoices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix("en") }

        // Prefer Premium, then Enhanced, preferring en-US
        let sorted = englishVoices.sorted { lhs, rhs in
            if lhs.quality != rhs.quality {
                return lhs.quality.rawValue > rhs.quality.rawValue
            }
            let lhsUS = lhs.language == "en-US"
            let rhsUS = rhs.language == "en-US"
            if lhsUS != rhsUS { return lhsUS }
            return lhs.name < rhs.name
        }
        return sorted.first ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    func speak(_ text: String, rate: Float = AVSpeechUtteranceDefaultSpeechRate, voiceIdentifier: String? = nil) async {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestEnglishVoice(preferredIdentifier: voiceIdentifier)
        utterance.rate = rate
        utterance.postUtteranceDelay = 0.2

        await withCheckedContinuation { continuation in
            self.activeContinuation = continuation
            self.synthesizer.speak(utterance)
        }
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        finishContinuation()
    }

    private func finishContinuation() {
        let cont = activeContinuation
        activeContinuation = nil
        cont?.resume()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.finishContinuation()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.finishContinuation()
        }
    }
}
