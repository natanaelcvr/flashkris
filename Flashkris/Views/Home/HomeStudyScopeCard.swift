import SwiftUI
import FlashkrisCore

struct HomeScopeChipOption: Identifiable, Hashable {
    let id: String
    let title: String
    let count: Int
    let scope: StudyScope
}

struct HomeStudyScopeCard: View {
    @Binding var selectedScope: StudyScope
    let quickOptions: [HomeScopeChipOption]
    let customGroups: [CategoryGroupModel]
    let hierarchyPrefixes: [[String]]
    let readyCount: Int
    let remainingNewToday: Int
    let dailyNewLimit: Int
    let routeDisplayName: String
    let isCarPlayConnected: Bool

    var body: some View {
        Group {
            Picker("Scope", selection: $selectedScope) {
                Text("All Cards (Random)").tag(StudyScope.all)
                ForEach(customGroups) { group in
                    Text("Preset: \(group.name)")
                        .tag(StudyScope.customGroup(name: group.name, prefixes: group.categoryPrefixes))
                }
                ForEach(hierarchyPrefixes, id: \.self) { prefix in
                    Text(prefix.joined(separator: " › "))
                        .tag(StudyScope.categoryPrefix(prefix))
                }
            }
            .pickerStyle(.navigationLink)

            if quickOptions.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: FlashkrisTheme.Spacing.sm) {
                        ForEach(quickOptions) { option in
                            let isSelected = option.scope == selectedScope
                            Button {
                                selectedScope = option.scope
                            } label: {
                                Text("\(option.title) (\(option.count))")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, FlashkrisTheme.Spacing.md)
                                    .padding(.vertical, FlashkrisTheme.Spacing.sm)
                                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                                    .background(
                                        isSelected ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(
                                                isSelected ? Color.accentColor.opacity(0.45) : .clear,
                                                lineWidth: FlashkrisTheme.Stroke.hairline
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, FlashkrisTheme.Spacing.xs)
                }
                .scrollIndicators(.hidden)
            }

            LabeledContent("Ready to study") {
                Text("\(readyCount) cards")
                    .monospacedDigit()
            }

            LabeledContent("New cards left today") {
                Text("\(remainingNewToday) / \(dailyNewLimit)")
                    .monospacedDigit()
            }

            LabeledContent("Audio output") {
                Label(
                    routeDisplayName,
                    systemImage: isCarPlayConnected ? "car.fill" : "speaker.wave.2.fill"
                )
                .labelStyle(.titleAndIcon)
                .foregroundStyle(isCarPlayConnected ? Color.accentColor : .secondary)
            }
        }
    }
}
