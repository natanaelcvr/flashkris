import XCTest
@testable import FlashkrisCore

final class VoiceCommandParserTests: XCTestCase {
    private let parser = VoiceCommandParser()

    func testParsesDirectLettersAndHomophones() {
        XCTAssertEqual(parser.parse(transcript: "A"), .answer(.a))
        XCTAssertEqual(parser.parse(transcript: "bee"), .answer(.b))
        XCTAssertEqual(parser.parse(transcript: "Option see"), .answer(.c))
        XCTAssertEqual(parser.parse(transcript: "letter dee"), .answer(.d))
        XCTAssertEqual(parser.parse(transcript: "echo"), .answer(.e))
    }

    func testRespectsAllowedLetters() {
        let allowed: Set<ChoiceLetter> = [.a, .b, .c]
        XCTAssertNil(parser.parse(transcript: "E", allowedLetters: allowed))
        XCTAssertEqual(parser.parse(transcript: "B", allowedLetters: allowed), .answer(.b))
    }

    func testParsesSelfCorrectionLastLetterWins() {
        XCTAssertEqual(parser.parse(transcript: "A no B"), .answer(.b))
    }

    func testParsesControlCommands() {
        XCTAssertEqual(parser.parse(transcript: "repeat"), .repeatCard)
        XCTAssertEqual(parser.parse(transcript: "I don't know"), .skip)
        XCTAssertEqual(parser.parse(transcript: "skip"), .skip)
        XCTAssertEqual(parser.parse(transcript: "pause"), .pause)
        XCTAssertEqual(parser.parse(transcript: "stop"), .pause)
        XCTAssertEqual(parser.parse(transcript: "explain please"), .explain)
    }
}
