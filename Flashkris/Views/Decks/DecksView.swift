import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import FlashkrisCore

struct DecksView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SyncCoordinator.self) private var syncCoordinator

    @Query(sort: \DeckModel.name) private var decks: [DeckModel]
    @Query private var cards: [CardModel]
    @Query(
        filter: #Predicate<CategoryGroupModel> { !$0.deleted },
        sort: \CategoryGroupModel.name
    ) private var groups: [CategoryGroupModel]
    @Query private var settingsList: [UserSettingsModel]

    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var importMessage: String?
    @State private var presetSheetMode: PresetEditorSheetMode?

    private var serverURLConfigured: Bool {
        !(settingsList.first?.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private var availableCategoryPrefixes: [[String]] {
        var seen = Set<[String]>()
        for card in cards {
            let path = card.categoryPath
            guard !path.isEmpty else { continue }
            for depth in 1...path.count {
                seen.insert(Array(path.prefix(depth)))
            }
        }
        return seen.sorted { $0.joined(separator: " › ") < $1.joined(separator: " › ") }
    }

    var body: some View {
        let cardCountsByDeck = Dictionary(grouping: cards, by: \.deckId).mapValues(\.count)
        let prefixes = availableCategoryPrefixes

        NavigationStack {
            List {
                Section("Import") {
                    Button {
                        showFileImporter = true
                    } label: {
                        HStack {
                            Label("Import Deck from Files", systemImage: "doc.badge.plus")
                            if isImporting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isImporting)

                    if let status = importMessage ?? syncCoordinator.lastStatusMessage {
                        Text(status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Installed Decks (\(decks.count))") {
                    if decks.isEmpty {
                        ContentUnavailableView(
                            "No Decks Installed",
                            systemImage: "rectangle.stack",
                            description: Text("Import a deck.json file or sync from your TVBox.")
                        )
                    } else {
                        ForEach(decks) { deck in
                            let count = cardCountsByDeck[deck.id] ?? 0
                            VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                                Text(deck.name)
                                    .font(.headline)
                                Text("\(count) cards · v\(deck.version)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, FlashkrisTheme.Spacing.xs)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    deleteDeck(deck)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete deck") {
                                deleteDeck(deck)
                            }
                        }
                    }
                }

                Section("Custom Category Presets (\(groups.count))") {
                    if groups.isEmpty {
                        ContentUnavailableView(
                            "No Presets Yet",
                            systemImage: "folder.badge.plus",
                            description: Text("Combine multiple categories (e.g., Cardio + Renal) into one session.")
                        )
                    } else {
                        ForEach(groups) { group in
                            let labels = group.categoryPrefixes.map { $0.joined(separator: " › ") }
                            Button {
                                presetSheetMode = .edit(group)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: FlashkrisTheme.Spacing.xs) {
                                        Text(group.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text(labels, format: .list(type: .and))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !group.synced {
                                        Image(systemName: "icloud.and.arrow.up")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .accessibilityLabel("Pending sync")
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    softDeleteGroup(group)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete preset") {
                                softDeleteGroup(group)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Decks")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: triggerManualSync) {
                        if syncCoordinator.isSyncing {
                            ProgressView()
                        } else {
                            Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(syncCoordinator.isSyncing || !serverURLConfigured)
                }

                ToolbarItem(placement: .primaryAction) {
                    Button("New Preset", systemImage: "plus") {
                        presetSheetMode = .new
                    }
                    .disabled(prefixes.isEmpty)
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .sheet(item: $presetSheetMode) { mode in
                switch mode {
                case .new:
                    CategoryGroupEditorSheet(
                        existingGroup: nil,
                        availablePrefixes: prefixes
                    ) { name, selectedPrefixes in
                        let created = CategoryGroupModel(
                            name: name,
                            categoryPrefixes: selectedPrefixes,
                            synced: false
                        )
                        modelContext.insert(created)
                        try? modelContext.save()
                        Task {
                            await syncCoordinator.sync(modelContext: modelContext, silent: true)
                        }
                    }
                case .edit(let group):
                    CategoryGroupEditorSheet(
                        existingGroup: group,
                        availablePrefixes: prefixes
                    ) { name, selectedPrefixes in
                        group.name = name
                        group.updatePrefixes(selectedPrefixes)
                        group.markDirty()
                        try? modelContext.save()
                        Task {
                            await syncCoordinator.sync(modelContext: modelContext, silent: true)
                        }
                    }
                }
            }
        }
    }

    private func triggerManualSync() {
        Task {
            await syncCoordinator.sync(modelContext: modelContext, silent: false)
        }
    }

    private func deleteDeck(_ deck: DeckModel) {
        let deckId = deck.id
        let cardDesc = FetchDescriptor<CardModel>(predicate: #Predicate { $0.deckId == deckId })
        if let deckCards = try? modelContext.fetch(cardDesc) {
            for card in deckCards {
                modelContext.delete(card)
            }
        }
        modelContext.delete(deck)
        try? modelContext.save()
        importMessage = "Deleted deck '\(deck.name)'."
    }

    private func softDeleteGroup(_ group: CategoryGroupModel) {
        group.deleted = true
        group.markDirty()
        try? modelContext.save()
        Task {
            await syncCoordinator.sync(modelContext: modelContext, silent: true)
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importMessage = "Import failed: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            isImporting = true
            importMessage = "Importing deck…"
            Task {
                defer { isImporting = false }
                do {
                    let payload = try await Task.detached(priority: .userInitiated) {
                        try Self.readAndDecodeDeck(at: url)
                    }.value
                    try DeckImporter.upsertDeck(payload, into: modelContext)
                    importMessage = "Imported '\(payload.name)' (\(payload.cards.count) cards)."
                } catch {
                    importMessage = "Invalid deck.json: \(error.localizedDescription)"
                }
            }
        }
    }

    nonisolated private static func readAndDecodeDeck(at url: URL) throws -> DeckPayload {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(DeckPayload.self, from: data)
    }
}
