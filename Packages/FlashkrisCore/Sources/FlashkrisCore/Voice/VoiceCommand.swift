import Foundation

public enum VoiceCommand: Equatable, Sendable {
    case answer(ChoiceLetter)
    case reveal
    case markCorrect
    case markWrong
    case repeatCard
    case skip
    case pause
    case resume
    case stop
    case explain
    case next
}
