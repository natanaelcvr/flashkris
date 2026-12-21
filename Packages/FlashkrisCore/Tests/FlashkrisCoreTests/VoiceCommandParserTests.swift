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
        XCTAssertEqual(parser.parse(transcript: "F"), .answer(.f))
        XCTAssertEqual(parser.parse(transcript: "option eff"), .answer(.f))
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
        XCTAssertEqual(parser.parse(transcript: "stop"), .stop)
        XCTAssertEqual(parser.parse(transcript: "stop and save"), .stop)
        XCTAssertEqual(parser.parse(transcript: "quit"), .stop)
        XCTAssertEqual(parser.parse(transcript: "end session"), .stop)
        XCTAssertEqual(parser.parse(transcript: "exit"), .stop)
        XCTAssertEqual(parser.parse(transcript: "close"), .stop)
        XCTAssertEqual(parser.parse(transcript: "explain please"), .explain)
        XCTAssertEqual(parser.parse(transcript: "next"), .next)
        XCTAssertEqual(parser.parse(transcript: "next question"), .next)
        XCTAssertEqual(parser.parse(transcript: "continue"), .next)
    }

    func testParsesOpenCardPreRevealAndGradingCommands() {
        XCTAssertEqual(parser.parse(transcript: "reveal", mode: .openPreReveal), .reveal)
        XCTAssertEqual(parser.parse(transcript: "answer", mode: .openPreReveal), .reveal)
        XCTAssertEqual(parser.parse(transcript: "show answer", mode: .openPreReveal), .reveal)
        XCTAssertEqual(parser.parse(transcript: "skip", mode: .openPreReveal), .skip)
        XCTAssertEqual(parser.parse(transcript: "I don't know", mode: .openPreReveal), .skip)
        XCTAssertNil(parser.parse(transcript: "A", mode: .openPreReveal))

        XCTAssertEqual(parser.parse(transcript: "got it", mode: .openGrading), .markCorrect)
        XCTAssertEqual(parser.parse(transcript: "correct", mode: .openGrading), .markCorrect)
        XCTAssertEqual(parser.parse(transcript: "missed", mode: .openGrading), .markWrong)
        XCTAssertEqual(parser.parse(transcript: "wrong", mode: .openGrading), .markWrong)
        XCTAssertEqual(parser.parse(transcript: "explain", mode: .openGrading), .explain)
        XCTAssertEqual(parser.parse(transcript: "repeat", mode: .openGrading), .repeatCard)

        XCTAssertEqual(parser.parse(transcript: "explain", mode: .postAnswer), .explain)
        XCTAssertEqual(parser.parse(transcript: "repeat", mode: .postAnswer), .repeatCard)
        XCTAssertEqual(parser.parse(transcript: "next", mode: .postAnswer), .next)
        XCTAssertEqual(parser.parse(transcript: "exit", mode: .postAnswer), .stop)
        XCTAssertEqual(parser.parse(transcript: "close", mode: .postAnswer), .stop)
    }

    func testPausedModeOnlyAcceptsResumeOrStopCommands() {
        XCTAssertEqual(parser.parse(transcript: "resume", mode: .paused), .resume)
        XCTAssertEqual(parser.parse(transcript: "continue", mode: .paused), .resume)
        XCTAssertEqual(parser.parse(transcript: "unpause", mode: .paused), .resume)
        XCTAssertEqual(parser.parse(transcript: "start", mode: .paused), .resume)

        XCTAssertEqual(parser.parse(transcript: "exit", mode: .paused), .stop)
        XCTAssertEqual(parser.parse(transcript: "close", mode: .paused), .stop)
        XCTAssertEqual(parser.parse(transcript: "stop", mode: .paused), .stop)
        XCTAssertEqual(parser.parse(transcript: "quit", mode: .paused), .stop)
        XCTAssertEqual(parser.parse(transcript: "end", mode: .paused), .stop)

        XCTAssertNil(parser.parse(transcript: "A", mode: .paused))
        XCTAssertNil(parser.parse(transcript: "repeat", mode: .paused))
        XCTAssertNil(parser.parse(transcript: "skip", mode: .paused))
        XCTAssertNil(parser.parse(transcript: "explain", mode: .paused))
        XCTAssertNil(parser.parse(transcript: "pause", mode: .paused))
        XCTAssertNil(parser.parse(transcript: "I don't know", mode: .paused))
    }
}
