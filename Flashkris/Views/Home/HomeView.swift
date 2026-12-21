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

    @State private var viewModel = HomeViewModel()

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
        hasher.combine(states.count)
        hasher.combine(reviews.count)
        hasher.combine(customGroups.count)
        for group in customGroups {
            hasher.combine(group.id)
            hasher.combine(group.updatedAt)
        }
        hasher.combine(dailyGoal)
        hasher.combine(dailyNewLimit)
        return hasher.finalize()
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    HomeTodayGoalCard(todayStats: viewModel.todayStats)
                }

                Section("Study Scope") {
                    HomeStudyScopeCard(
                        selectedScope: $viewModel.selectedScope,
                        quickOptions: viewModel.quickOptions,
                        customGroups: customGroups,
                        hierarchyPrefixes: viewModel.hierarchyPrefixes,
                        readyCount: viewModel.queuedCards.count,
                        remainingNewToday: viewModel.remainingNewToday,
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
            .safeAreaInset(edge: .bottom) {
                HomeStartSessionDock(
                    isCarPlayConnected: controller.isCarPlayConnected,
                    isDisabled: viewModel.queuedCards.isEmpty
                ) {
                    startSession()
                }
            }
            .task(id: refreshToken) {
                refreshSnapshot()
            }
            .onAppear {
                refreshSnapshot()
            }
        }
    }

    private func refreshSnapshot() {
        viewModel.refresh(
            cards: cards,
            states: states,
            reviews: reviews,
            customGroups: customGroups,
            dailyGoal: dailyGoal,
            dailyNewLimit: dailyNewLimit
        )
    }

    private func startSession() {
        let resolvedSettings = activeSettings ?? DeckImporter.ensureSettings(in: modelContext)
        controller.startSession(
            cards: viewModel.queuedCards,
            modelContext: modelContext,
            settings: resolvedSettings,
            answeredToday: viewModel.todayStats.answeredCount
        )
        onSessionStarted()
    }
}
