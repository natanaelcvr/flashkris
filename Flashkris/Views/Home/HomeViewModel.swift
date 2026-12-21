import Foundation
import Observation
import FlashkrisCore

/// Holds derived Home study metrics and queue state outside `View.body` to avoid O(N) JSON decoding on every render.
@MainActor
@Observable
final class HomeViewModel {
    var selectedScope: StudyScope = .all {
        didSet {
            guard selectedScope != oldValue else { return }
            rebuildQueueForSelectedScope()
        }
    }

    private(set) var todayStats = TodayStats(answeredCount: 0, correctCount: 0, dailyGoal: 50, currentStreakDays: 0)
    private(set) var remainingNewToday: Int = 20
    private(set) var hierarchyPrefixes: [[String]] = []
    private(set) var quickOptions: [HomeScopeChipOption] = []
    private(set) var queuedCards: [CardDTO] = []

    @ObservationIgnored private let queueBuilder = StudyQueueBuilder()
    @ObservationIgnored private let statsCalculator = StatsCalculator()

    @ObservationIgnored private var cachedCardDTOs: [CardDTO] = []
    @ObservationIgnored private var cachedStateMap: [String: CardStateDTO] = [:]

    func refresh(
        cards: [CardModel],
        states: [CardStateModel],
        reviews: [ReviewLogModel],
        customGroups: [CategoryGroupModel],
        dailyGoal: Int,
        dailyNewLimit: Int
    ) {
        let now = Date.now
        let cardDTOs = cards.map { $0.toDTO() }
        let stateMap = Dictionary(uniqueKeysWithValues: states.map { ($0.cardId, $0.toDTO()) })
        let reviewDTOs = reviews.map { $0.toDTO() }

        cachedCardDTOs = cardDTOs
        cachedStateMap = stateMap

        todayStats = statsCalculator.todayStats(reviews: reviewDTOs, dailyGoal: dailyGoal, now: now)
        remainingNewToday = statsCalculator.remainingNewCardsLimit(reviews: reviewDTOs, dailyLimit: dailyNewLimit, now: now)

        let prefixes = buildUniquePrefixes(from: cardDTOs)
        hierarchyPrefixes = prefixes

        validateSelectedScope(customGroups: customGroups, prefixes: prefixes)

        quickOptions = buildQuickOptions(
            cards: cardDTOs,
            stateMap: stateMap,
            customGroups: customGroups,
            remainingNewLimit: remainingNewToday,
            prefixes: prefixes,
            now: now
        )

        rebuildQueueForSelectedScope(now: now)
    }

    private func validateSelectedScope(customGroups: [CategoryGroupModel], prefixes: [[String]]) {
        switch selectedScope {
        case .all, .uncategorized, .cardIDs:
            break
        case .categoryPrefix(let selectedPrefix):
            if !prefixes.contains(selectedPrefix) {
                selectedScope = .all
            }
        case .customGroup(let name, let groupPrefixes):
            let exists = customGroups.contains {
                $0.name == name && $0.categoryPrefixes == groupPrefixes
            }
            if !exists {
                selectedScope = .all
            }
        }
    }

    private func rebuildQueueForSelectedScope(now: Date = .now) {
        queuedCards = queueBuilder.buildQueue(
            cards: cachedCardDTOs,
            statesByCardID: cachedStateMap,
            scope: selectedScope,
            remainingNewLimit: remainingNewToday,
            now: now
        )
    }

    private func buildUniquePrefixes(from cardDTOs: [CardDTO]) -> [[String]] {
        var seen = Set<[String]>()
        for card in cardDTOs {
            let path = card.categoryPath
            guard !path.isEmpty else { continue }
            for depth in 1...path.count {
                seen.insert(Array(path.prefix(depth)))
            }
        }
        return seen.sorted { $0.joined(separator: " › ") < $1.joined(separator: " › ") }
    }

    private func buildQuickOptions(
        cards: [CardDTO],
        stateMap: [String: CardStateDTO],
        customGroups: [CategoryGroupModel],
        remainingNewLimit: Int,
        prefixes: [[String]],
        now: Date
    ) -> [HomeScopeChipOption] {
        var options: [HomeScopeChipOption] = [
            HomeScopeChipOption(
                id: "all",
                title: "All Cards",
                count: readyCount(cards: cards, stateMap: stateMap, scope: .all, remainingNewLimit: remainingNewLimit, now: now),
                scope: .all
            ),
        ]

        for group in customGroups.prefix(3) {
            let scope = StudyScope.customGroup(name: group.name, prefixes: group.categoryPrefixes)
            options.append(
                HomeScopeChipOption(
                    id: "preset-\(group.id)",
                    title: group.name,
                    count: readyCount(cards: cards, stateMap: stateMap, scope: scope, remainingNewLimit: remainingNewLimit, now: now),
                    scope: scope
                )
            )
        }

        for prefix in prefixes.filter({ $0.count == 1 }).prefix(4) {
            let title = prefix.joined(separator: " › ")
            let scope = StudyScope.categoryPrefix(prefix)
            options.append(
                HomeScopeChipOption(
                    id: "prefix-\(title)",
                    title: title,
                    count: readyCount(cards: cards, stateMap: stateMap, scope: scope, remainingNewLimit: remainingNewLimit, now: now),
                    scope: scope
                )
            )
        }

        return options
    }

    private func readyCount(
        cards: [CardDTO],
        stateMap: [String: CardStateDTO],
        scope: StudyScope,
        remainingNewLimit: Int,
        now: Date
    ) -> Int {
        var dueCount = 0
        var newCount = 0
        for card in cards where scope.matches(card: card) {
            guard let state = stateMap[card.id], state.reps > 0 else {
                newCount += 1
                continue
            }
            let dueDate = ISO8601.parse(state.due) ?? now
            if dueDate <= now {
                dueCount += 1
            }
        }
        return dueCount + min(max(0, remainingNewLimit), newCount)
    }
}
