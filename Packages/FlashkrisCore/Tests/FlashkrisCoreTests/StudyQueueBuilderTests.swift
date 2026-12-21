import XCTest
@testable import FlashkrisCore

struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

final class StudyQueueBuilderTests: XCTestCase {
    private let builder = StudyQueueBuilder()

    private func makeCard(id: String, path: [String]) -> CardDTO {
        CardDTO(
            id: id,
            categoryPath: path,
            question: "Question \(id)?",
            choices: [
                ChoiceDTO(letter: "A", text: "One"),
                ChoiceDTO(letter: "B", text: "Two"),
            ],
            correctLetter: "A"
        )
    }

    func testDueCardsAppearBeforeNewCardsAndRespectScope() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let cards = [
            makeCard(id: "due-cardio", path: ["Internal Medicine", "Cardiology"]),
            makeCard(id: "future-cardio", path: ["Internal Medicine", "Cardiology"]),
            makeCard(id: "new-cardio-1", path: ["Internal Medicine", "Cardiology"]),
            makeCard(id: "new-cardio-2", path: ["Internal Medicine", "Cardiology"]),
            makeCard(id: "new-renal", path: ["Internal Medicine", "Renal"]),
        ]

        let states: [String: CardStateDTO] = [
            "due-cardio": CardStateDTO(
                cardId: "due-cardio",
                due: ISO8601.format(now.addingTimeInterval(-3600)),
                stability: 2, difficulty: 5, elapsedDays: 1, scheduledDays: 1,
                learningSteps: 0, reps: 2, lapses: 0, state: 2, lastReview: nil,
                updatedAt: ISO8601.format(now)
            ),
            "future-cardio": CardStateDTO(
                cardId: "future-cardio",
                due: ISO8601.format(now.addingTimeInterval(86400)),
                stability: 5, difficulty: 5, elapsedDays: 1, scheduledDays: 5,
                learningSteps: 0, reps: 2, lapses: 0, state: 2, lastReview: nil,
                updatedAt: ISO8601.format(now)
            ),
        ]

        var rng = SeededRNG(seed: 42)
        let queue = builder.buildQueue(
            cards: cards,
            statesByCardID: states,
            scope: .categoryPrefix(["Internal Medicine", "Cardiology"]),
            remainingNewLimit: 1,
            now: now,
            using: &rng
        )

        XCTAssertEqual(queue.count, 2)
        XCTAssertEqual(queue[0].id, "due-cardio")
        XCTAssertTrue(["new-cardio-1", "new-cardio-2"].contains(queue[1].id))
    }

    func testRequeueWrongCardInsertsWithinThreeToFivePositions() {
        let cards = (1...8).map { makeCard(id: "c\($0)", path: ["Med"]) }
        let missed = makeCard(id: "missed", path: ["Med"])
        var rng = SeededRNG(seed: 7)

        let updated = builder.requeueWrongCard(missed, into: cards, offsetRange: 3...5, using: &rng)
        let idx = updated.firstIndex { $0.id == "missed" }
        XCTAssertNotNil(idx)
        XCTAssertTrue((3...5).contains(idx!))
    }

    func testUncategorizedScopeMatchesOnlyEmptyCategoryPath() {
        let cards = [
            makeCard(id: "uncat", path: []),
            makeCard(id: "cat", path: ["Internal Medicine"]),
        ]
        var rng = SeededRNG(seed: 1)
        let queue = builder.buildQueue(
            cards: cards,
            statesByCardID: [:],
            scope: .uncategorized,
            remainingNewLimit: 10,
            using: &rng
        )
        XCTAssertEqual(queue.map(\.id), ["uncat"])
    }
}
