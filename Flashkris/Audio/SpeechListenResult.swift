import Foundation
import FlashkrisCore

enum SpeechListenResult: Sendable, Equatable {
    case command(VoiceCommand, transcript: String)
    case timedOut
    case cancelled
    case unavailable
}
