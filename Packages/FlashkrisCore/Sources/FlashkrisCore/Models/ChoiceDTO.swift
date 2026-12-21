import Foundation

public struct ChoiceDTO: Codable, Sendable, Equatable, Hashable {
    public let letter: String
    public let text: String

    public init(letter: String, text: String) {
        self.letter = letter.uppercased()
        self.text = text
    }

    public var choiceLetter: ChoiceLetter? {
        ChoiceLetter(parsing: letter)
    }
}
