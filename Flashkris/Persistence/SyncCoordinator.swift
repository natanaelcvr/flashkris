import Foundation
import Observation
import OSLog
import SwiftData
import FlashkrisCore

/// Coordinates offline-first bi-directional sync between local SwiftData models and the TVBox homelab backend.
@MainActor
@Observable
final class SyncCoordinator {
    private static let logger = Logger(subsystem: "com.natanaelcvr.flashkris", category: "SyncCoordinator")

    private(set) var isSyncing: Bool = false
    private(set) var lastStatusMessage: String?
    private(set) var lastSyncedAt: Date?

    func sync(modelContext: ModelContext, silent: Bool) async {
        guard !isSyncing else { return }

        let settings = DeckImporter.ensureSettings(in: modelContext)
        let trimmedURL = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            if !silent {
                lastStatusMessage = "Set your TVBox server URL in Settings first."
            }
            return
        }

        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            if !silent {
                lastStatusMessage = "Set your TVBox API token in Settings first."
            }
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let client = try SyncClient(baseURLString: trimmedURL, apiToken: token)

            // 1. Push unsynced review logs & FSRS card states
            let unsyncedReviews = try modelContext.fetch(
                FetchDescriptor<ReviewLogModel>(predicate: #Predicate { !$0.synced })
            )
            let unsyncedStates = try modelContext.fetch(
                FetchDescriptor<CardStateModel>(predicate: #Predicate { !$0.synced })
            )
            if !unsyncedReviews.isEmpty || !unsyncedStates.isEmpty {
                _ = try await client.pushReviews(
                    reviews: unsyncedReviews.map { $0.toDTO() },
                    cardStates: unsyncedStates.map { $0.toDTO() }
                )
                unsyncedReviews.forEach { $0.synced = true }
                unsyncedStates.forEach { $0.synced = true }
                try modelContext.save()
            }

            // 2. Push unsynced custom category groups (including soft-deleted tombstones)
            let unsyncedGroups = try modelContext.fetch(
                FetchDescriptor<CategoryGroupModel>(predicate: #Predicate { !$0.synced })
            )
            for group in unsyncedGroups {
                let saved = try await client.upsertGroup(group.toDTO())
                group.apply(dto: saved, synced: true)
            }
            if !unsyncedGroups.isEmpty {
                try modelContext.save()
            }

            // 3. Push unsynced user settings
            if !settings.synced {
                let savedSettings = try await client.upsertSettings(settings.toDTO())
                settings.apply(dto: savedSettings, synced: true)
                try modelContext.save()
            }

            // 4. Pull updated decks
            let summaries = try await client.listDecks()
            let localDecks = try modelContext.fetch(FetchDescriptor<DeckModel>())
            let localDecksByID = Dictionary(uniqueKeysWithValues: localDecks.map { ($0.id, $0) })

            var updatedDecks = 0
            for summary in summaries {
                let local = localDecksByID[summary.id]
                if local == nil || local?.version != summary.version || local?.updatedAt != summary.updatedAt {
                    let fullDeck = try await client.fetchDeck(id: summary.id)
                    try DeckImporter.upsertDeck(fullDeck, into: modelContext)
                    updatedDecks += 1
                }
            }

            // 5. Pull and merge state updates since cursor using chronological ISO-8601 LWW
            let pulled = try await client.pullState(since: settings.lastSyncCursor)

            let allStates = try modelContext.fetch(FetchDescriptor<CardStateModel>())
            let statesByCardID = Dictionary(uniqueKeysWithValues: allStates.map { ($0.cardId, $0) })
            for stateDTO in pulled.cardStates {
                if let existing = statesByCardID[stateDTO.cardId] {
                    if ISO8601.isNewerOrEqual(stateDTO.updatedAt, than: existing.updatedAt) {
                        existing.apply(dto: stateDTO, synced: true)
                    }
                } else {
                    modelContext.insert(CardStateModel(from: stateDTO, synced: true))
                }
            }

            let allReviews = try modelContext.fetch(FetchDescriptor<ReviewLogModel>())
            let existingReviewIDs = Set(allReviews.map(\.id))
            for reviewDTO in pulled.reviews where !existingReviewIDs.contains(reviewDTO.id) {
                modelContext.insert(ReviewLogModel(from: reviewDTO, synced: true))
            }

            // Fetch ALL local groups (including soft-deleted tombstones) so LWW merges deletions properly.
            let allGroups = try modelContext.fetch(FetchDescriptor<CategoryGroupModel>())
            let groupsByID = Dictionary(uniqueKeysWithValues: allGroups.map { ($0.id, $0) })
            for groupDTO in pulled.groups {
                if let existing = groupsByID[groupDTO.id] {
                    if ISO8601.isNewerOrEqual(groupDTO.updatedAt, than: existing.updatedAt) {
                        existing.apply(dto: groupDTO, synced: true)
                    }
                } else if !groupDTO.deleted {
                    modelContext.insert(CategoryGroupModel(
                        id: groupDTO.id,
                        name: groupDTO.name,
                        categoryPrefixes: groupDTO.categoryPrefixes,
                        updatedAt: groupDTO.updatedAt,
                        deleted: groupDTO.deleted,
                        synced: true
                    ))
                }
            }

            if let remoteSettings = pulled.settings,
               ISO8601.isNewerOrEqual(remoteSettings.updatedAt, than: settings.updatedAt) {
                settings.apply(dto: remoteSettings, synced: true)
            }

            settings.lastSyncCursor = pulled.serverTime
            try modelContext.save()

            lastSyncedAt = .now
            lastStatusMessage = "Synced cleanly. Updated \(updatedDecks) deck(s), pushed \(unsyncedReviews.count) review(s) and \(unsyncedGroups.count) preset(s), pulled \(pulled.reviews.count) review(s)."
        } catch is CancellationError {
            return
        } catch {
            Self.logger.error("Sync failed: \(error.localizedDescription, privacy: .public)")
            if !silent {
                lastStatusMessage = Self.userMessage(for: error)
            }
        }
    }

    static func userMessage(for error: Error) -> String {
        switch error {
        case let syncError as SyncClientError:
            return syncError.localizedDescription
        case let urlError as URLError where urlError.code == .notConnectedToInternet || urlError.code == .cannotConnectToHost || urlError.code == .timedOut:
            return "Could not reach TVBox. Check Tailscale connection and try again."
        default:
            return "Sync failed: \(error.localizedDescription)"
        }
    }
}
