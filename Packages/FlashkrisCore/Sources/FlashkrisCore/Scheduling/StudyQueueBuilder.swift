import Foundation

public struct StudyQueueBuilder: Sendable {
    public init() {}

    /// Builds a study queue: due review cards first (shuffled), then new cards up to `remainingNewLimit` (shuffled).
    public func buildQueue(
        cards: [CardDTO],
        statesByCardID: [String: CardStateDTO],
        scope: StudyScope,
        remainingNewLimit: Int,
        now: Date = .now
    ) -> [CardDTO] {
        var rng = SystemRandomNumberGenerator()
        return buildQueue(
            cards: cards,
            statesByCardID: statesByCardID,
            scope: scope,
            remainingNewLimit: remainingNewLimit,
            now: now,
            using: &rng
        )
    }

    public func buildQueue<R: RandomNumberGenerator>(
        cards: [CardDTO],
        statesByCardID: [String: CardStateDTO],
        scope: StudyScope,
        remainingNewLimit: Int,
        now: Date = .now,
        using rng: inout R
    ) -> [CardDTO] {
        let scoped = cards.filter { scope.matches(card: $0) }

        var dueCards: [CardDTO] = []
        var newCards: [CardDTO] = []

        for card in scoped {
            guard let state = statesByCardID[card.id], state.reps > 0 else {
                newCards.append(card)
                continue
            }
            let dueDate = ISO8601.parse(state.due) ?? now
            if dueDate <= now {
                dueCards.append(card)
            }
        }

        dueCards.shuffle(using: &rng)
        newCards.shuffle(using: &rng)

        let clampedNewLimit = max(0, remainingNewLimit)
        let selectedNew = Array(newCards.prefix(clampedNewLimit))
        return dueCards + selectedNew
    }

    /// Re-inserts a missed card into the remaining queue 3 to 5 cards later (or at the end if fewer cards remain).
    public func requeueWrongCard(
        _ card: CardDTO,
        into remainingQueue: [CardDTO],
        offsetRange: ClosedRange<Int> = 3...5
    ) -> [CardDTO] {
        var rng = SystemRandomNumberGenerator()
        return requeueWrongCard(card, into: remainingQueue, offsetRange: offsetRange, using: &rng)
    }

    public func requeueWrongCard<R: RandomNumberGenerator>(
        _ card: CardDTO,
        into remainingQueue: [CardDTO],
        offsetRange: ClosedRange<Int> = 3...5,
        using rng: inout R
    ) -> [CardDTO] {
        let offset = Int.random(in: offsetRange, using: &rng)
        let insertionIndex = min(offset, remainingQueue.count)
        var updated = remainingQueue
        updated.insert(card, at: insertionIndex)
        return updated
    }
}
