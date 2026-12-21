import Foundation

enum HistoryChartMetric: String, CaseIterable, Identifiable {
    case volume = "Volume"
    case accuracy = "Accuracy %"

    var id: String { rawValue }
}
