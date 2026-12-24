import AVFoundation
import Foundation

@MainActor
protocol SpeechSynthesizing: AnyObject {
    func speak(
        _ text: String,
        rate: Float,
        voiceIdentifier: String?,
        onWillSpeakRange: (@MainActor (NSRange) -> Void)?
    ) async
    func stop()
}

extension SpeechSynthesizing {
    func speak(_ text: String, rate: Float, voiceIdentifier: String?) async {
        await speak(text, rate: rate, voiceIdentifier: voiceIdentifier, onWillSpeakRange: nil)
    }
}
