import SwiftUI
import SwiftData
import FlashkrisCore

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(VoiceStudyController.self) private var controller
    @Environment(SyncCoordinator.self) private var syncCoordinator

    @State private var selectedTab: AppTab = .study
    @State private var showActiveSession = false

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Study", systemImage: "car.fill", value: .study) {
                HomeView(onSessionStarted: presentActiveSession)
            }

            Tab("Reports", systemImage: "chart.bar.fill", value: .reports) {
                ReportsView(onStartSession: presentReportsSession)
            }

            Tab("Decks", systemImage: "rectangle.stack.fill", value: .decks) {
                DecksView()
            }

            Tab("Settings", systemImage: "gearshape.fill", value: .settings) {
                SettingsView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .fullScreenCover(isPresented: $showActiveSession) {
            ActiveSessionView(onClose: handleSessionExit)
        }
        .task {
            await initializeAppState()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task {
                await syncCoordinator.sync(modelContext: modelContext, silent: true)
            }
        }
    }

    private func presentActiveSession() {
        showActiveSession = true
    }

    private func presentReportsSession() {
        selectedTab = .study
        showActiveSession = true
    }

    private func handleSessionExit() {
        controller.stopSession()
        showActiveSession = false
    }

    private func initializeAppState() async {
        _ = DeckImporter.ensureSettings(in: modelContext)
        #if DEBUG
        applyDebugResetAndImportIfRequested()
        #endif
        controller.onSessionDidPauseOrFinish = { [syncCoordinator, modelContext] in
            Task { @MainActor in
                await syncCoordinator.sync(modelContext: modelContext, silent: true)
            }
        }
        controller.onSessionShouldClose = {
            showActiveSession = false
        }
        await syncCoordinator.sync(modelContext: modelContext, silent: true)
    }

    #if DEBUG
    private func applyDebugResetAndImportIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        let resetIndex = args.firstIndex(of: "-importResetDeckPath")
        let upsertIndex = args.firstIndex(of: "-importDeckPath")

        let isReset: Bool
        let idx: Int
        if let resetIndex, resetIndex + 1 < args.count {
            isReset = true
            idx = resetIndex
        } else if let upsertIndex, upsertIndex + 1 < args.count {
            isReset = false
            idx = upsertIndex
        } else {
            return
        }

        let pathArg = args[idx + 1]
        let fileURL: URL
        if pathArg.hasPrefix("/") {
            fileURL = URL(fileURLWithPath: pathArg)
        } else {
            let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            fileURL = (docsDir ?? URL(fileURLWithPath: ".")).appendingPathComponent(pathArg)
        }

        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(DeckPayload.self, from: data) else {
            return
        }

        if isReset {
            if let decks = try? modelContext.fetch(FetchDescriptor<DeckModel>()) {
                decks.forEach { modelContext.delete($0) }
            }
            if let cards = try? modelContext.fetch(FetchDescriptor<CardModel>()) {
                cards.forEach { modelContext.delete($0) }
            }
            if let groups = try? modelContext.fetch(FetchDescriptor<CategoryGroupModel>()) {
                groups.forEach { modelContext.delete($0) }
            }
            if let states = try? modelContext.fetch(FetchDescriptor<CardStateModel>()) {
                states.forEach { modelContext.delete($0) }
            }
            if let reviews = try? modelContext.fetch(FetchDescriptor<ReviewLogModel>()) {
                reviews.forEach { modelContext.delete($0) }
            }
            let settings = DeckImporter.ensureSettings(in: modelContext)
            settings.serverURL = ""
            settings.lastSyncCursor = nil
            try? modelContext.save()
        }

        try? DeckImporter.upsertDeck(payload, into: modelContext)
    }
    #endif
}
