import XCTest
@testable import FlashkrisCore

final class FSRSSchedulerTests: XCTestCase {
    private let scheduler = FSRSScheduler()

    func testFirstCorrectReviewMapsToGoodAndSchedulesFutureDueDate() throws {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let result = try scheduler.review(
            cardId: "card-1",
            currentState: nil,
            isCorrect: true,
            now: now
        )

        XCTAssertEqual(result.rating, 3)
        XCTAssertEqual(result.updatedState.cardId, "card-1")
        XCTAssertEqual(result.updatedState.reps, 1)
        XCTAssertEqual(result.updatedState.lapses, 0)
        XCTAssertGreaterThan(result.updatedState.stability, 0)
        let due = try XCTUnwrap(ISO8601.parse(result.updatedState.due))
        XCTAssertGreaterThan(due, now)
        XCTAssertNotNil(result.updatedState.lastReview)
    }

    func testWrongReviewMapsToAgainAndRoundTripsDTOState() throws {
        let t0 = Date(timeIntervalSince1970: 1_760_000_000)
        let first = try scheduler.review(
            cardId: "card-2",
            currentState: nil,
            isCorrect: true,
            now: t0
        )

        let t1 = t0.addingTimeInterval(3600)
        let second = try scheduler.review(
            cardId: "card-2",
            currentState: first.updatedState,
            isCorrect: false,
            now: t1
        )

        XCTAssertEqual(second.rating, 1)
        XCTAssertEqual(second.updatedState.reps, 2)
        let roundTrippedCard = FSRSScheduler.toFSRSCard(state: second.updatedState, now: t1)
        XCTAssertEqual(roundTrippedCard.reps, 2)
        XCTAssertEqual(roundTrippedCard.stability, second.updatedState.stability, accuracy: 0.0001)
    }

    func testISO8601ParsesWithAndWithoutFractionalSeconds() {
        let withFractional = ISO8601.parse("2026-12-20T12:00:00.123Z")
        let withoutFractional = ISO8601.parse("2026-12-20T12:00:00Z")

        XCTAssertNotNil(withFractional)
        XCTAssertNotNil(withoutFractional)
    }

    func testISO8601IsNewerOrEqualComparesChronologicallyAcrossFormats() {
        // Lexicographically "Z" > ".", which previously caused older server timestamps to win LWW.
        XCTAssertFalse(ISO8601.isNewerOrEqual("2026-12-21T20:00:00Z", than: "2026-12-21T20:00:00.850Z"))
        XCTAssertTrue(ISO8601.isNewerOrEqual("2026-12-21T20:00:00.850Z", than: "2026-12-21T20:00:00Z"))
        XCTAssertTrue(ISO8601.isNewerOrEqual("2026-12-21T20:00:00.000Z", than: "2026-12-21T20:00:00Z"))
    }
}
