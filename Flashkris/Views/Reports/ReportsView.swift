import SwiftUI
import SwiftData
import FlashkrisCore

struct ReportsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(VoiceStudyController.self) private var controller

    @Query private var cards: [CardModel]
    @Query private var states: [CardStateModel]
    @Query private var reviews: [ReviewLogModel]
    @Query private var settingsList: [UserSettingsModel]

    let onStartSession: () -> Void

    @State private var selectedMetric: HistoryChartMetric = .volume

    private let calculator = StatsCalculator()
    private let queueBuilder = StudyQueueBuilder()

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
        let cardsByID = Dictionary(uniqueKeysWithValues: cardDTOs.map { ($0.id, $0) })
        let questionsByID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0.question) })
        let reviewDTOs = reviews.map { $0.toDTO() }
        let today = calculator.todayStats(reviews: reviewDTOs, dailyGoal: dailyGoal)
        let history30 = calculator.history(reviews: reviewDTOs, days: 30)
        let activeHistory30 = history30.filter { $0.answeredCount > 0 }
        let categoryStats = calculator.accuracyByCategory(reviews: reviewDTOs)
        let mostMissed = calculator.mostMissedCards(reviews: reviewDTOs, limit: 25)
        let rankedMissedCards = mostMissed.compactMap { cardsByID[$0.cardId] }

        NavigationStack {
            List {
                Section {
                    ReportsTodayStrip(today: today)
                }

                Section("Last 30 Days") {
                    ReportsHistoryChartSection(
                        selectedMetric: $selectedMetric,
                        history30: history30,
                        activeHistory30: activeHistory30,
                        dailyGoal: today.dailyGoal
                    )
                }

                Section("Weakest Categories") {
                    ReportsCategorySection(
                        categoryStats: categoryStats,
                        onPracticeCategory: { categoryPath in
                            startCategorySession(
                                categoryPath: categoryPath,
                                cardDTOs: cardDTOs,
                                reviewDTOs: reviewDTOs,
                                answeredToday: today.answeredCount
                            )
                        }
                    )
                }

                Section("Most-Missed Cards") {
                    ReportsMostMissedSection(
                        mostMissed: mostMissed,
                        rankedMissedCards: rankedMissedCards,
                        questionsByID: questionsByID,
                        onPracticeMissed: {
                            startMissedSession(
                                cards: rankedMissedCards,
                                answeredToday: today.answeredCount
                            )
                        }
                    )
                }
            }
            .navigationTitle("Reports")
        }
    }

    private func startMissedSession(cards: [CardDTO], answeredToday: Int) {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        controller.startSession(
            cards: cards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: answeredToday
        )
        onStartSession()
    }

    private func startCategorySession(
        categoryPath: [String],
        cardDTOs: [CardDTO],
        reviewDTOs: [ReviewLogDTO],
        answeredToday: Int
    ) {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        let stateMap = Dictionary(uniqueKeysWithValues: states.map { ($0.cardId, $0.toDTO()) })
        let remainingNew = calculator.remainingNewCardsLimit(reviews: reviewDTOs, dailyLimit: dailyNewLimit)
        let scope: StudyScope = categoryPath == ["Uncategorized"] ? .all : .categoryPrefix(categoryPath)
        var scopedCards = queueBuilder.buildQueue(
            cards: cardDTOs,
            statesByCardID: stateMap,
            scope: scope,
            remainingNewLimit: remainingNew
        )
        if scopedCards.isEmpty {
            scopedCards = cardDTOs.filter { scope.matches(card: $0) }
        }
        guard !scopedCards.isEmpty else { return }
        controller.startSession(
            cards: scopedCards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: answeredToday
        )
        onStartSession()
    }
}
