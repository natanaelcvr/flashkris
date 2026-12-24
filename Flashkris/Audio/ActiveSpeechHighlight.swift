import Foundation
import FlashkrisCore

enum SpeechHighlightTarget: Equatable, Sendable {
    case question
    case choice(ChoiceLetter)
    case openAnswer
    case explanation
}

struct ActiveSpeechHighlight: Equatable, Sendable {
    let target: SpeechHighlightTarget
    let utf16Range: NSRange?
}
