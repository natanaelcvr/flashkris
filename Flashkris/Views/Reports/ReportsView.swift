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

    @State private var viewModel = ReportsViewModel()
    @State private var selectedMetric: HistoryChartMetric = .volume

    private var activeSettings: UserSettingsModel? {
        settingsList.first
    }

    private var dailyGoal: Int {
        activeSettings?.dailyGoalCards ?? 50
    }

    private var dailyNewLimit: Int {
        activeSettings?.dailyNewCardsLimit ?? 20
    }

    private var refreshToken: Int {
        var hasher = Hasher()
        hasher.combine(cards.count)
        hasher.combine(reviews.count)
        hasher.combine(dailyGoal)
        return hasher.finalize()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ReportsTodayStrip(today: viewModel.today)
                }

                Section("Last 30 Days") {
                    ReportsHistoryChartSection(
                        selectedMetric: $selectedMetric,
                        history30: viewModel.history30,
                        activeHistory30: viewModel.activeHistory30,
                        dailyGoal: viewModel.today.dailyGoal
                    )
                }

                Section("Weakest Categories") {
                    ReportsCategorySection(
                        categoryStats: viewModel.categoryStats,
                        onPracticeCategory: startCategorySession
                    )
                }

                Section("Most-Missed Cards") {
                    ReportsMostMissedSection(
                        mostMissed: viewModel.mostMissed,
                        rankedMissedCards: viewModel.rankedMissedCards,
                        questionsByID: viewModel.questionsByID,
                        onPracticeMissed: startMissedSession
                    )
                }
            }
            .navigationTitle("Reports")
            .task(id: refreshToken) {
                refreshSnapshot()
            }
            .onAppear {
                refreshSnapshot()
            }
        }
    }

    private func refreshSnapshot() {
        viewModel.refresh(cards: cards, reviews: reviews, dailyGoal: dailyGoal)
    }

    private func startMissedSession() {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        controller.startSession(
            cards: viewModel.rankedMissedCards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: viewModel.today.answeredCount
        )
        onStartSession()
    }

    private func startCategorySession(categoryPath: [String]) {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        let scopedCards = viewModel.buildCategorySessionCards(
            categoryPath: categoryPath,
            states: states,
            dailyNewLimit: dailyNewLimit
        )
        guard !scopedCards.isEmpty else { return }
        controller.startSession(
            cards: scopedCards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: viewModel.today.answeredCount
        )
        onStartSession()
    }
}
