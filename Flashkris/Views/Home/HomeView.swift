import SwiftUI
import SwiftData
import FlashkrisCore

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(VoiceStudyController.self) private var controller

    @Query private var cards: [CardModel]
    @Query private var states: [CardStateModel]
    @Query private var reviews: [ReviewLogModel]
    @Query(
        filter: #Predicate<CategoryGroupModel> { !$0.deleted },
        sort: \CategoryGroupModel.name
    ) private var customGroups: [CategoryGroupModel]
    @Query private var settingsList: [UserSettingsModel]

    let onSessionStarted: () -> Void

    @State private var selectedScope: StudyScope = .all

    private let queueBuilder = StudyQueueBuilder()
    private let statsCalculator = StatsCalculator()

    private var activeSettings: UserSettingsModel? {
        settingsList.first
    }

    private var dailyGoal: Int {
        activeSettings?.dailyGoalCards ?? 50
    }

    private var dailyNewLimit: Int {
        activeSettings?.dailyNewCardsLimit ?? 20
    }

    var body: some View {
        let cardDTOs = cards.map { $0.toDTO() }
        let stateMap = Dictionary(uniqueKeysWithValues: states.map { ($0.cardId, $0.toDTO()) })
        let reviewDTOs = reviews.map { $0.toDTO() }
        let todayStats = statsCalculator.todayStats(reviews: reviewDTOs, dailyGoal: dailyGoal)
        let remainingNewToday = statsCalculator.remainingNewCardsLimit(reviews: reviewDTOs, dailyLimit: dailyNewLimit)
        let prefixes = buildUniquePrefixes(from: cardDTOs)
        let queued = queueBuilder.buildQueue(
            cards: cardDTOs,
            statesByCardID: stateMap,
            scope: selectedScope,
            remainingNewLimit: remainingNewToday
        )
        let quickOptions = buildQuickOptions(
            cards: cardDTOs,
            stateMap: stateMap,
            remainingNewLimit: remainingNewToday,
            prefixes: prefixes
        )

        NavigationStack {
            List {
                Section("Today") {
                    HomeTodayGoalCard(todayStats: todayStats)
                }

                Section("Study Scope") {
                    HomeStudyScopeCard(
                        selectedScope: $selectedScope,
                        quickOptions: quickOptions,
                        customGroups: customGroups,
                        hierarchyPrefixes: prefixes,
                        readyCount: queued.count,
                        remainingNewToday: remainingNewToday,
                        dailyNewLimit: dailyNewLimit,
                        routeDisplayName: controller.routeDisplayName,
                        isCarPlayConnected: controller.isCarPlayConnected
                    )
                }

                if let errorMessage = controller.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(FlashkrisTheme.Colors.wrong)
                    }
                }
            }
            .navigationTitle("Flashkris")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Label(
                        controller.isCarPlayConnected ? "CarPlay Ready" : controller.routeDisplayName,
                        systemImage: controller.isCarPlayConnected ? "car.fill" : "speaker.wave.2.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(controller.isCarPlayConnected ? Color.accentColor : .secondary)
                    .padding(.horizontal, FlashkrisTheme.Spacing.md)
                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
                    .background(Color(.tertiarySystemFill), in: Capsule())
                }
            }
            .safeAreaInset(edge: .bottom) {
                HomeStartSessionDock(
                    isCarPlayConnected: controller.isCarPlayConnected,
                    isDisabled: queued.isEmpty
                ) {
                    startSession(with: queued, answeredToday: todayStats.answeredCount)
                }
            }
        }
    }

    private func startSession(with queuedCards: [CardDTO], answeredToday: Int) {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        controller.startSession(
            cards: queuedCards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: answeredToday
        )
        onSessionStarted()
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
        remainingNewLimit: Int,
        prefixes: [[String]]
    ) -> [HomeScopeChipOption] {
        let now = Date()
        var options: [HomeScopeChipOption] = [
            HomeScopeChipOption(
                id: "all",
                title: "All Cards",
                count: readyCount(cards: cards, stateMap: stateMap, scope: .all, remainingNewLimit: remainingNewLimit, now: now),
                scope: .all
            )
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
