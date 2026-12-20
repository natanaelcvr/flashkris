import SwiftUI
import SwiftData
import FlashkrisCore

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(VoiceStudyController.self) private var controller

    @Query private var cards: [CardModel]
    @Query private var states: [CardStateModel]
    @Query private var reviews: [ReviewLogModel]
    @Query(filter: #Predicate<CategoryGroupModel> { !$0.deleted }) private var customGroups: [CategoryGroupModel]
    @Query private var settingsList: [UserSettingsModel]

    let onSessionStarted: () -> Void

    @State private var selectedScope: StudyScope = .all

    private let queueBuilder = StudyQueueBuilder()
    private let statsCalculator = StatsCalculator()

    private var settings: UserSettingsModel {
        settingsList.first ?? DeckImporter.ensureSettings(in: modelContext)
    }

    private var uniqueHierarchyPrefixes: [[String]] {
        var seen = Set<[String]>()
        for card in cards {
            let path = card.categoryPath
            for depth in 1...max(1, path.count) where depth <= path.count {
                seen.insert(Array(path.prefix(depth)))
            }
        }
        return seen.sorted { $0.joined(separator: " › ") < $1.joined(separator: " › ") }
    }

    private var todayStats: TodayStats {
        statsCalculator.todayStats(
            reviews: reviews.map { $0.toDTO() },
            dailyGoal: settings.dailyGoalCards
        )
    }

    private var queuedCards: [CardDTO] {
        let stateMap = Dictionary(uniqueKeysWithValues: states.map { ($0.cardId, $0.toDTO()) })
        return queueBuilder.buildQueue(
            cards: cards.map { $0.toDTO() },
            statesByCardID: stateMap,
            scope: selectedScope,
            remainingNewLimit: settings.dailyNewCardsLimit
        )
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(todayStats.answeredCount) / \(todayStats.dailyGoal) cards")
                                .font(.title2.bold())
                            Text("Accuracy \(Int(todayStats.accuracyPercent.rounded()))% · Streak \(todayStats.currentStreakDays)d")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: todayStats.goalReached ? "checkmark.seal.fill" : "flame.fill")
                            .font(.largeTitle)
                            .foregroundStyle(todayStats.goalReached ? .green : .orange)
                    }
                    .padding(.vertical, 4)
                }

                Section("Study Scope") {
                    Picker("Scope", selection: $selectedScope) {
                        Text("All Cards (Random)").tag(StudyScope.all)
                        ForEach(customGroups) { group in
                            Text("Preset: \(group.name)")
                                .tag(StudyScope.customGroup(name: group.name, prefixes: group.categoryPrefixes))
                        }
                        ForEach(uniqueHierarchyPrefixes, id: \.self) { prefix in
                            Text(prefix.joined(separator: " › "))
                                .tag(StudyScope.categoryPrefix(prefix))
                        }
                    }
                    .pickerStyle(.navigationLink)

                    LabeledContent("Ready to study", value: "\(queuedCards.count) cards")
                }

                Section {
                    Button {
                        controller.startSession(
                            cards: queuedCards,
                            modelContext: modelContext,
                            settings: settings,
                            answeredToday: todayStats.answeredCount
                        )
                        onSessionStarted()
                    } label: {
                        Label("Start Driving Session", systemImage: "play.circle.fill")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(queuedCards.isEmpty)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if let errorMessage = controller.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Flashkris")
        }
    }
}
