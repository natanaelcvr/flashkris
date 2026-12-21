import Foundation
import FlashkrisCore

@MainActor
protocol SpeechRecognizing: AnyObject {
    var lastUnavailableReason: String? { get }
    func requestPermissions() async -> Bool
    func listenOnce(
        mode: VoiceListenMode,
        timeoutSeconds: Double,
        onTranscriptUpdate: (@MainActor @Sendable (String) -> Void)?,
        onAudioLevelUpdate: (@MainActor @Sendable (Float) -> Void)?
    ) async -> SpeechListenResult
    func cancel()
}
