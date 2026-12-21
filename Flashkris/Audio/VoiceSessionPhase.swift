import Foundation

enum VoiceSessionPhase: String, Sendable {
    case idle = "Ready"
    case readingQuestion = "Reading Question"
    case readingChoices = "Reading Choices"
    case listening = "Listening"
    case repeatingChoices = "Repeating Choices"
    case revealing = "Feedback"
    case awaitingGrade = "Got It or Missed"
    case awaitingNext = "Explain or Next"
    case explaining = "Explanation"
    case interrupted = "Audio Interrupted"
    case paused = "Paused"
    case completed = "Session Complete"

    var isAnsweringWindow: Bool {
        switch self {
        case .readingQuestion, .readingChoices, .listening, .repeatingChoices:
            true
        case .idle, .revealing, .awaitingGrade, .awaitingNext, .explaining, .interrupted, .paused, .completed:
            false
        }
    }

    var isActiveLoop: Bool {
        switch self {
        case .readingQuestion, .readingChoices, .listening, .repeatingChoices, .revealing, .awaitingGrade, .awaitingNext, .explaining:
            true
        case .idle, .interrupted, .paused, .completed:
            false
        }
    }
}
