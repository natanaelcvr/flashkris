import Foundation

public enum VoiceCommand: Equatable, Sendable {
    case answer(ChoiceLetter)
    case repeatCard
    case skip
    case pause
    case explain
}

/// Parses spoken English transcripts from SFSpeechRecognizer into letters (A-E) or study commands.
/// Designed to handle common speech-to-text homophones in noisy car cabins (e.g., "bee" -> B, "see" -> C).
public struct VoiceCommandParser: Sendable {
    public static let contextualStrings: [String] = [
        "A", "B", "C", "D", "E",
        "Option A", "Option B", "Option C", "Option D", "Option E",
        "Letter A", "Letter B", "Letter C", "Letter D", "Letter E",
        "Repeat", "Skip", "I don't know", "Pause", "Stop", "Explain"
    ]

    public init() {}

    public func parse(transcript: String, allowedLetters: Set<ChoiceLetter> = Set(ChoiceLetter.allCases)) -> VoiceCommand? {
        let cleaned = transcript
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return nil }

        // Check multi-word and control commands first
        if cleaned.contains("i don't know") || cleaned.contains("dont know") || cleaned.contains("don't know") {
            return .skip
        }

        let tokens = cleaned
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return nil }

        for token in tokens.reversed() {
            switch token {
            case "pause", "stop", "quit", "end":
                return .pause
            case "repeat", "again":
                return .repeatCard
            case "skip", "pass", "next":
                return .skip
            case "explain", "explanation", "why":
                return .explain
            default:
                continue
            }
        }

        // Look for explicit "option X" / "letter X" / "choice X" / "answer X"
        let prefixes: Set<String> = ["option", "letter", "choice", "answer"]
        for index in 0..<(tokens.count - 1) where prefixes.contains(tokens[index]) {
            if let letter = mapTokenToLetter(tokens[index + 1]), allowedLetters.contains(letter) {
                return .answer(letter)
            }
        }

        // Fall back to the last recognizable letter token (handles self-corrections like "A no B")
        for token in tokens.reversed() {
            if let letter = mapTokenToLetter(token), allowedLetters.contains(letter) {
                return .answer(letter)
            }
        }

        return nil
    }

    private func mapTokenToLetter(_ token: String) -> ChoiceLetter? {
        switch token {
        case "a", "ay", "eh", "hey", "alpha":
            return .a
        case "b", "be", "bee", "bravo":
            return .b
        case "c", "ce", "see", "sea", "charlie":
            return .c
        case "d", "de", "dee", "delta":
            return .d
        case "e", "ee", "echo":
            return .e
        default:
            return nil
        }
    }
}
