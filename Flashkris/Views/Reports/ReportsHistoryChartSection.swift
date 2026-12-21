import Charts
import SwiftUI
import FlashkrisCore

struct ReportsHistoryChartSection: View {
    @Binding var selectedMetric: HistoryChartMetric
    let history30: [DailyHistoryPoint]
    let activeHistory30: [DailyHistoryPoint]
    let dailyGoal: Int

    var body: some View {
        VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.md) {
            Picker("Metric", selection: $selectedMetric) {
                ForEach(HistoryChartMetric.allCases) { metric in
                    Text(metric.rawValue).tag(metric)
                }
            }
            .pickerStyle(.segmented)

            if activeHistory30.isEmpty {
                ContentUnavailableView(
                    "No Recent Activity",
                    systemImage: "chart.bar",
                    description: Text("Complete a study session to see your 30-day history.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, FlashkrisTheme.Spacing.sm)
            } else if selectedMetric == .volume {
                Chart {
                    ForEach(history30) { point in
                        BarMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value("Cards", point.answeredCount)
                        )
                        .foregroundStyle(Color.accentColor.gradient)
                        .clipShape(.rect(cornerRadius: 3))
                        .accessibilityLabel(point.day.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue("\(point.answeredCount) cards")
                    }

                    RuleMark(y: .value("Goal", dailyGoal))
                        .foregroundStyle(.secondary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text("Goal: \(dailyGoal)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                }
                .accessibilityLabel("Cards answered in the last 30 days")
                .frame(height: 180)
                .padding(.vertical, FlashkrisTheme.Spacing.xs)
            } else {
                Chart {
                    ForEach(activeHistory30) { point in
                        LineMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value("Accuracy", point.accuracyPercent)
                        )
                        .foregroundStyle(FlashkrisTheme.Colors.correct)
                        .interpolationMethod(.monotone)
                        .accessibilityLabel(point.day.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue(
                            "\(point.accuracyFraction.formatted(.percent.precision(.fractionLength(0)))) accuracy"
                        )

                        PointMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value("Accuracy", point.accuracyPercent)
                        )
                        .foregroundStyle(FlashkrisTheme.Colors.correct)
                        .accessibilityHidden(true)
                    }

                    RuleMark(y: .value("Target", 70))
                        .foregroundStyle(FlashkrisTheme.Colors.streak.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text(0.70, format: .percent.precision(.fractionLength(0)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                }
                .accessibilityLabel("Daily accuracy percentage in the last 30 days")
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let pct = value.as(Int.self) {
                                Text(Double(pct) / 100.0, format: .percent.precision(.fractionLength(0)))
                                    .font(.caption)
                            }
                        }
                    }
                }
                .frame(height: 180)
                .padding(.vertical, FlashkrisTheme.Spacing.xs)
            }
        }
        .padding(.vertical, FlashkrisTheme.Spacing.xs)
    }
}
