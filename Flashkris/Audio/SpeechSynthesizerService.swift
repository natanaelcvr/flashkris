import AVFoundation
import Foundation

/// Async wrapper around native AVSpeechSynthesizer preferring installed English Premium / Enhanced voices.
@MainActor
final class SpeechSynthesizerService: NSObject, AVSpeechSynthesizerDelegate, SpeechSynthesizing {
    static let defaultSpeechRate = Double(AVSpeechUtteranceDefaultSpeechRate)
    static let minRatePercent = 70
    static let maxRatePercent = 150
    static let ratePercentStep = 5

    private let synthesizer = AVSpeechSynthesizer()
    private var activeContinuation: CheckedContinuation<Void, Never>?
    private var activeUtteranceID: ObjectIdentifier?
    private var activeRangeHandler: (@MainActor (NSRange) -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Converts an AVSpeechUtterance rate (where `AVSpeechUtteranceDefaultSpeechRate` = 100%) into a percentage.
    static func ratePercentage(for rate: Double) -> Int {
        guard defaultSpeechRate > 0 else { return 100 }
        let raw = Int(((rate / defaultSpeechRate) * 100.0).rounded())
        return min(max(raw, minRatePercent), maxRatePercent)
    }

    /// Converts a percentage relative to normal speed (100% = `AVSpeechUtteranceDefaultSpeechRate`) into an AVSpeechUtterance rate.
    static func speechRate(forPercentage percent: Int) -> Double {
        let clampedPercent = min(max(percent, minRatePercent), maxRatePercent)
        let scaled = (Double(clampedPercent) / 100.0) * defaultSpeechRate
        return min(
            max(scaled, Double(AVSpeechUtteranceMinimumSpeechRate)),
            Double(AVSpeechUtteranceMaximumSpeechRate)
        )
    }

    /// Returns only installed English Enhanced and Premium voices, sorted Premium-first with Zoe prioritized.
    static func installedEnhancedAndPremiumEnglishVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                voice.language.lowercased().hasPrefix("en")
                    && (voice.quality == .premium || voice.quality == .enhanced)
            }
            .sorted { lhs, rhs in
                if lhs.quality != rhs.quality {
                    return lhs.quality.rawValue > rhs.quality.rawValue
                }
                let lhsZoe = lhs.name.localizedCaseInsensitiveContains("zoe")
                let rhsZoe = rhs.name.localizedCaseInsensitiveContains("zoe")
                if lhsZoe != rhsZoe { return lhsZoe }
                let lhsUS = lhs.language == "en-US"
                let rhsUS = rhs.language == "en-US"
                if lhsUS != rhsUS { return lhsUS }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    static func qualityLabel(for quality: AVSpeechSynthesisVoiceQuality) -> String {
        switch quality {
        case .premium: "Premium"
        case .enhanced: "Enhanced"
        default: "Default"
        }
    }

    static func bestEnglishVoice(preferredIdentifier: String? = nil) -> AVSpeechSynthesisVoice? {
        if let preferredIdentifier, let explicit = AVSpeechSynthesisVoice(identifier: preferredIdentifier) {
            return explicit
        }
        if let topQuality = installedEnhancedAndPremiumEnglishVoices().first {
            return topQuality
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    func speak(
        _ text: String,
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        voiceIdentifier: String? = nil,
        onWillSpeakRange: (@MainActor (NSRange) -> Void)? = nil
    ) async {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestEnglishVoice(preferredIdentifier: voiceIdentifier)
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        utterance.postUtteranceDelay = 0.2
        let utteranceID = ObjectIdentifier(utterance)

        await withCheckedContinuation { continuation in
            self.activeUtteranceID = utteranceID
            self.activeContinuation = continuation
            self.activeRangeHandler = onWillSpeakRange
            self.synthesizer.speak(utterance)
        }
    }

    func stop() {
        activeUtteranceID = nil
        activeRangeHandler = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        finishContinuation()
    }

    private func finishContinuation() {
        activeUtteranceID = nil
        activeRangeHandler = nil
        let cont = activeContinuation
        activeContinuation = nil
        cont?.resume()
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtteranceID == utteranceID else { return }
            self.activeRangeHandler?(characterRange)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtteranceID == utteranceID else { return }
            self.finishContinuation()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtteranceID == utteranceID else { return }
            self.finishContinuation()
        }
    }
}
