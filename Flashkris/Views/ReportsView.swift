import Charts
import SwiftUI
import SwiftData
import FlashkrisCore

struct ReportsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(VoiceStudyController.self) private var controller

    @Query private var cards: [CardModel]
    @Query private var reviews: [ReviewLogModel]
    @Query private var settingsList: [UserSettingsModel]

    let onStartMissedSession: () -> Void

    private let calculator = StatsCalculator()

    private var reviewDTOs: [ReviewLogDTO] {
        reviews.map { $0.toDTO() }
    }

    private var settings: UserSettingsModel {
        settingsList.first ?? DeckImporter.ensureSettings(in: modelContext)
    }

    private var today: TodayStats {
        calculator.todayStats(reviews: reviewDTOs, dailyGoal: settings.dailyGoalCards)
    }

    private var history30: [DailyHistoryPoint] {
        calculator.history(reviews: reviewDTOs, days: 30)
    }

    private var categoryStats: [CategoryAccuracyStat] {
        calculator.accuracyByCategory(reviews: reviewDTOs)
    }

    private var mostMissed: [MissedCardStat] {
        calculator.mostMissedCards(reviews: reviewDTOs, limit: 25)
    }

    var body: some View {
        NavigationStack {
            List {
                // 1. Today Panel
                Section("Today") {
                    LabeledContent("Answered / Goal", value: "\(today.answeredCount) / \(today.dailyGoal)")
                    LabeledContent("Accuracy", value: "\(Int(today.accuracyPercent.rounded()))%")
                    LabeledContent("Streak", value: "\(today.currentStreakDays) days")
                }

                // 2. 30-Day History Chart
                Section("Last 30 Days") {
                    Chart(history30) { point in
                        BarMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value("Cards", point.answeredCount)
                        )
                        .foregroundStyle(.blue.gradient)
                    }
                    .frame(height: 160)
                    .padding(.vertical, 8)
                }

                // 3. Accuracy by Category (Worst First)
                Section("Accuracy by Category (Weakest First)") {
                    if categoryStats.isEmpty {
                        Text("No reviews yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(categoryStats) { stat in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(stat.categoryLabel).font(.subheadline)
                                    Text("\(stat.correctCount)/\(stat.answeredCount) correct")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(Int(stat.accuracyPercent.rounded()))%")
                                    .font(.headline)
                                    .foregroundStyle(stat.accuracyPercent < 70 ? .red : .primary)
                            }
                        }
                    }
                }

                // 4. Most-Missed Cards + Practice Session
                Section("Most-Missed Cards") {
                    if mostMissed.isEmpty {
                        Text("No missed cards recorded yet.").foregroundStyle(.secondary)
                    } else {
                        Button {
                            let missedIDs = Set(mostMissed.map(\.cardId))
                            let missedCards = cards
                                .filter { missedIDs.contains($0.id) }
                                .map { $0.toDTO() }
                            controller.startSession(
                                cards: missedCards,
                                modelContext: modelContext,
                                settings: settings,
                                answeredToday: today.answeredCount
                            )
                            onStartMissedSession()
                        } label: {
                            Label("Practice \(mostMissed.count) Most-Missed Cards", systemImage: "arrow.counterclockwise.circle.fill")
                                .font(.headline)
                        }

                        ForEach(mostMissed) { item in
                            let question = cards.first(where: { $0.id == item.cardId })?.question ?? item.cardId
                            VStack(alignment: .leading, spacing: 4) {
                                Text(question).lineLimit(2).font(.subheadline)
                                Text("Missed \(item.missCount) of \(item.totalAttempts) attempts (\(Int(item.accuracyPercent.rounded()))%)")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Reports")
        }
    }
}
