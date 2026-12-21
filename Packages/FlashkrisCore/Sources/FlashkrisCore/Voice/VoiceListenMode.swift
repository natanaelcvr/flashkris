import Foundation

public enum VoiceListenMode: Equatable, Sendable {
    case mcq(allowedLetters: Set<ChoiceLetter>)
    case openPreReveal
    case openGrading
    case postAnswer
    case paused
}
