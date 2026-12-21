import SwiftUI
import FlashkrisCore

struct AnswerTableView: View {
    let table: CardTableDTO

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: FlashkrisTheme.Spacing.md, verticalSpacing: FlashkrisTheme.Spacing.sm) {
                if !table.headers.isEmpty {
                    GridRow {
                        ForEach(table.headers.enumerated(), id: \.offset) { _, header in
                            Text(header)
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                }
                ForEach(table.rows.enumerated(), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(row.enumerated(), id: \.offset) { colIndex, cell in
                            Text(cell)
                                .font(colIndex == 0 ? .subheadline.weight(.semibold) : .subheadline)
                        }
                    }
                    if rowIndex < table.rows.count - 1 {
                        Divider().opacity(0.4)
                    }
                }
            }
            .padding(FlashkrisTheme.Spacing.md)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: FlashkrisTheme.Radius.small))
            .overlay(
                RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.small)
                    .stroke(Color(.separator).opacity(0.45), lineWidth: FlashkrisTheme.Stroke.hairline)
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Answer comparison table")
    }
}
