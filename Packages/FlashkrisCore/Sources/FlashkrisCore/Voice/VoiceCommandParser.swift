import Foundation

/// Parses spoken English transcripts from SFSpeechRecognizer into letters (A-F), open-card commands, or study controls.
/// Designed to handle common speech-to-text homophones in noisy car cabins (e.g., "bee" -> B, "see" -> C).
public struct VoiceCommandParser: Sendable {
    public static let contextualStrings: [String] = [
        "A", "B", "C", "D", "E", "F",
        "Option A", "Option B", "Option C", "Option D", "Option E", "Option F",
        "Letter A", "Letter B", "Letter C", "Letter D", "Letter E", "Letter F",
        "Reveal", "Answer", "Show answer",
        "Got it", "Correct", "Missed", "Wrong",
        "Repeat", "Skip", "I don't know", "Pause", "Resume", "Stop", "Exit", "Close", "Explain", "Next",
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
            .replacing("’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return nil }

        let tokens = cleaned
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return nil }

        // While paused, only listen for resume or save-and-exit commands to avoid false triggers.
        if mode == .paused {
            for token in tokens.reversed() {
                switch token {
                case "stop", "quit", "end", "exit", "close":
                    return .stop
                case "resume", "continue", "unpause", "start":
                    return .resume
                default:
                    continue
                }
            }
            return nil
        }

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
            case .postAnswer, .paused:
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
            case "stop", "quit", "end", "exit", "close":
                return .stop
            case "pause":
                return .pause
            case "repeat", "again":
                return .repeatCard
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

        case .paused:
            return nil
        }
    }

    private func mapTokenToLetter(_ token: String) -> ChoiceLetter? {
        switch token {
        case "a", "ay", "eh", "hey", "alpha": .a
        case "b", "be", "bee", "bravo": .b
        case "c", "ce", "see", "sea", "charlie": .c
        case "d", "de", "dee", "delta": .d
        case "e", "ee", "echo": .e
        case "f", "ef", "eff", "foxtrot": .f
        default: nil
        }
    }
}
