import Foundation

public enum VoiceCommand: Equatable, Sendable {
    case answer(ChoiceLetter)
    case reveal
    case markCorrect
    case markWrong
    case repeatCard
    case skip
    case pause
    case stop
    case explain
    case next
}

public enum VoiceListenMode: Equatable, Sendable {
    case mcq(allowedLetters: Set<ChoiceLetter>)
    case openPreReveal
    case openGrading
    case postAnswer
}

/// Parses spoken English transcripts from SFSpeechRecognizer into letters (A-F), open-card commands, or study controls.
/// Designed to handle common speech-to-text homophones in noisy car cabins (e.g., "bee" -> B, "see" -> C).
public struct VoiceCommandParser: Sendable {
    public static let contextualStrings: [String] = [
        "A", "B", "C", "D", "E", "F",
        "Option A", "Option B", "Option C", "Option D", "Option E", "Option F",
        "Letter A", "Letter B", "Letter C", "Letter D", "Letter E", "Letter F",
        "Reveal", "Answer", "Show answer",
        "Got it", "Correct", "Missed", "Wrong",
        "Repeat", "Skip", "I don't know", "Pause", "Stop", "Explain", "Next"
    ]

    public init() {}

    public func parse(
        transcript: String,
        allowedLetters: Set<ChoiceLetter> = Set(ChoiceLetter.allCases)
    ) -> VoiceCommand? {
        parse(transcript: transcript, mode: .mcq(allowedLetters: allowedLetters))
    }

    public func parse(transcript: String, mode: VoiceListenMode) -> VoiceCommand? {
        let cleaned = transcript
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return nil }

        let tokens = cleaned
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return nil }

        // Check multi-word phrases first.
        let hasDontKnow = cleaned.contains("i don't know")
            || cleaned.contains("dont know")
            || cleaned.contains("don't know")

        if hasDontKnow {
            switch mode {
            case .mcq, .openPreReveal:
                return .skip
            case .openGrading:
                return .markWrong
            case .postAnswer:
                break
            }
        }

        if mode == .openGrading {
            if cleaned.contains("got it") || cleaned.contains("knew it") {
                return .markCorrect
            }
        }

        // Global session control commands (latest token wins so self-correction works).
        for token in tokens.reversed() {
            switch token {
            case "stop", "quit", "end":
                return .stop
            case "pause":
                return .pause
            case "repeat", "again":
                if mode != .postAnswer {
                    return .repeatCard
                }
            case "explain", "explanation", "why":
                if mode != .openPreReveal {
                    return .explain
                }
            default:
                continue
            }
        }

        switch mode {
        case .mcq(let allowedLetters):
            for token in tokens.reversed() {
                switch token {
                case "skip", "pass":
                    return .skip
                case "next", "continue":
                    return .next
                default:
                    continue
                }
            }

            let prefixes: Set<String> = ["option", "letter", "choice", "answer"]
            for index in 0..<(tokens.count - 1) where prefixes.contains(tokens[index]) {
                if let letter = mapTokenToLetter(tokens[index + 1]), allowedLetters.contains(letter) {
                    return .answer(letter)
                }
            }

            for token in tokens.reversed() {
                if let letter = mapTokenToLetter(token), allowedLetters.contains(letter) {
                    return .answer(letter)
                }
            }
            return nil

        case .openPreReveal:
            for token in tokens.reversed() {
                switch token {
                case "reveal", "answer", "show", "flip":
                    return .reveal
                case "skip", "pass":
                    return .skip
                default:
                    continue
                }
            }
            return nil

        case .openGrading:
            for token in tokens.reversed() {
                switch token {
                case "correct", "right", "good", "yes", "pass":
                    return .markCorrect
                case "missed", "wrong", "incorrect", "forgot", "no", "fail":
                    return .markWrong
                default:
                    continue
                }
            }
            return nil

        case .postAnswer:
            for token in tokens.reversed() {
                switch token {
                case "next", "continue":
                    return .next
                default:
                    continue
                }
            }
            return nil
        }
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
        case "f", "ef", "eff", "foxtrot":
            return .f
        default:
            return nil
        }
    }
}
