import SwiftUI

struct CategoryGroupEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let existingGroup: CategoryGroupModel?
    let availablePrefixes: [[String]]
    let onSave: (String, [[String]]) -> Void

    @State private var name: String
    @State private var selectedPrefixes: Set<[String]>
    @State private var searchText: String = ""

    init(
        existingGroup: CategoryGroupModel?,
        availablePrefixes: [[String]],
        onSave: @escaping (String, [[String]]) -> Void
    ) {
        self.existingGroup = existingGroup
        self.availablePrefixes = availablePrefixes
        self.onSave = onSave
        _name = State(initialValue: existingGroup?.name ?? "")
        _selectedPrefixes = State(initialValue: Set(existingGroup?.categoryPrefixes ?? []))
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !selectedPrefixes.isEmpty
    }

    private var filteredPrefixes: [[String]] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return availablePrefixes }
        return availablePrefixes.filter {
            $0.joined(separator: " › ").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Preset Name") {
                    TextField("e.g., Cardio + Renal", text: $name)
                }

                Section("Categories (\(selectedPrefixes.count) selected)") {
                    if availablePrefixes.isEmpty {
                        ContentUnavailableView(
                            "No Categories",
                            systemImage: "folder",
                            description: Text("Import a deck first to pick categories.")
                        )
                    } else if filteredPrefixes.isEmpty {
                        ContentUnavailableView.search
                    } else {
                        ForEach(filteredPrefixes, id: \.self) { prefix in
                            let isSelected = selectedPrefixes.contains(prefix)
                            Button {
                                togglePrefix(prefix, isSelected: isSelected)
                            } label: {
                                HStack {
                                    Text(prefix.joined(separator: " › "))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Filter categories")
            .navigationTitle(existingGroup == nil ? "New Preset" : "Edit Preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: savePreset)
                        .disabled(!canSave)
                }
            }
        }
    }

    private func togglePrefix(_ prefix: [String], isSelected: Bool) {
        if isSelected {
            selectedPrefixes.remove(prefix)
        } else {
            selectedPrefixes.insert(prefix)
        }
    }

    private func savePreset() {
        let sorted = selectedPrefixes.sorted {
            $0.joined(separator: " › ") < $1.joined(separator: " › ")
        }
        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), sorted)
        dismiss()
    }
}
