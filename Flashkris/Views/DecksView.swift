import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import FlashkrisCore

struct DecksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DeckModel.name) private var decks: [DeckModel]
    @Query private var cards: [CardModel]
    @Query private var states: [CardStateModel]
    @Query private var reviews: [ReviewLogModel]
    @Query(filter: #Predicate<CategoryGroupModel> { !$0.deleted }) private var groups: [CategoryGroupModel]
    @Query private var settingsList: [UserSettingsModel]

    @State private var showFileImporter = false
    @State private var statusMessage: String?
    @State private var isSyncing = false

    private var settings: UserSettingsModel {
        settingsList.first ?? DeckImporter.ensureSettings(in: modelContext)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Actions") {
                    Button {
                        Task { await syncWithTVBox() }
                    } label: {
                        HStack {
                            Label("Sync with TVBox (Tailscale)", systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            if isSyncing { ProgressView() }
                        }
                    }
                    .disabled(isSyncing || settings.serverURL.isEmpty)

                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Import deck.json from Files", systemImage: "doc.badge.plus")
                    }
                }

                if let statusMessage {
                    Section("Status") {
                        Text(statusMessage).font(.footnote)
                    }
                }

                Section("Installed Decks (\(decks.count))") {
                    if decks.isEmpty {
                        Text("Import a deck.json or sync from your TVBox to get started.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(decks) { deck in
                            let count = cards.filter { $0.deckId == deck.id }.count
                            VStack(alignment: .leading) {
                                Text(deck.name).font(.headline)
                                Text("\(count) cards · v\(deck.version)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Custom Category Presets (\(groups.count))") {
                    if groups.isEmpty {
                        Text("Custom groups (e.g., Cardio + Renal) appear here once created or synced.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(groups) { group in
                            VStack(alignment: .leading) {
                                Text(group.name).font(.headline)
                                Text(group.categoryPrefixes.map { $0.joined(separator: " › ") }.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Decks")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            statusMessage = "Import failed: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let payload = try JSONDecoder().decode(DeckPayload.self, from: data)
                try DeckImporter.upsertDeck(payload, into: modelContext)
                statusMessage = "Imported '\(payload.name)' (\(payload.cards.count) cards)."
            } catch {
                statusMessage = "Invalid deck.json: \(error.localizedDescription)"
            }
        }
    }

    private func syncWithTVBox() async {
        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            statusMessage = "Set your TVBox API token in Settings first."
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        do {
            let client = try SyncClient(baseURLString: settings.serverURL, apiToken: token)

            // 1. Push unsynced reviews & card states
            let unsyncedReviews = reviews.filter { !$0.synced }
            let unsyncedStates = states.filter { !$0.synced }
            if !unsyncedReviews.isEmpty || !unsyncedStates.isEmpty {
                _ = try await client.pushReviews(
                    reviews: unsyncedReviews.map { $0.toDTO() },
                    cardStates: unsyncedStates.map { $0.toDTO() }
                )
                unsyncedReviews.forEach { $0.synced = true }
                unsyncedStates.forEach { $0.synced = true }
            }

            // 2. Pull updated decks
            let summaries = try await client.listDecks()
            var updatedDecks = 0
            for summary in summaries {
                let local = decks.first(where: { $0.id == summary.id })
                if local == nil || local?.version != summary.version || local?.updatedAt != summary.updatedAt {
                    let fullDeck = try await client.fetchDeck(id: summary.id)
                    try DeckImporter.upsertDeck(fullDeck, into: modelContext)
                    updatedDecks += 1
                }
            }

            // 3. Pull and merge state updates since cursor
            let pulled = try await client.pullState(since: settings.lastSyncCursor)
            for stateDTO in pulled.cardStates {
                if let existing = states.first(where: { $0.cardId == stateDTO.cardId }) {
                    if stateDTO.updatedAt >= existing.updatedAt {
                        existing.apply(dto: stateDTO, synced: true)
                    }
                } else {
                    modelContext.insert(CardStateModel(from: stateDTO, synced: true))
                }
            }
            let existingReviewIDs = Set(reviews.map(\.id))
            for reviewDTO in pulled.reviews where !existingReviewIDs.contains(reviewDTO.id) {
                modelContext.insert(ReviewLogModel(from: reviewDTO, synced: true))
            }
            for groupDTO in pulled.groups {
                if let existing = groups.first(where: { $0.id == groupDTO.id }) {
                    if groupDTO.updatedAt >= existing.updatedAt {
                        existing.name = groupDTO.name
                        existing.categoryPrefixesJSON = (try? JSONEncoder().encode(groupDTO.categoryPrefixes)) ?? existing.categoryPrefixesJSON
                        existing.updatedAt = groupDTO.updatedAt
                        existing.deleted = groupDTO.deleted
                    }
                } else if !groupDTO.deleted {
                    modelContext.insert(CategoryGroupModel(
                        id: groupDTO.id,
                        name: groupDTO.name,
                        categoryPrefixes: groupDTO.categoryPrefixes,
                        updatedAt: groupDTO.updatedAt,
                        deleted: groupDTO.deleted
                    ))
                }
            }
            settings.lastSyncCursor = pulled.serverTime
            try modelContext.save()

            statusMessage = "Synced cleanly. Updated \(updatedDecks) deck(s), pushed \(unsyncedReviews.count), pulled \(pulled.reviews.count) review(s)."
        } catch {
            statusMessage = "Sync failed: \(error.localizedDescription)"
        }
    }
}
