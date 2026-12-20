import SwiftUI
import SwiftData

@main
struct FlashkrisApp: App {
    @State private var studyController = VoiceStudyController()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(studyController)
        }
        .modelContainer(for: [
            DeckModel.self,
            CardModel.self,
            CardStateModel.self,
            ReviewLogModel.self,
            CategoryGroupModel.self,
            UserSettingsModel.self,
        ])
    }
}

struct RootTabView: View {
    @Environment(VoiceStudyController.self) private var controller
    @State private var selectedTab = 0
    @State private var showActiveSession = false

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(onSessionStarted: { showActiveSession = true })
                .tabItem { Label("Study", systemImage: "car.fill") }
                .tag(0)

            ReportsView(onStartMissedSession: {
                selectedTab = 0
                showActiveSession = true
            })
            .tabItem { Label("Reports", systemImage: "chart.bar.fill") }
            .tag(1)

            DecksView()
                .tabItem { Label("Decks", systemImage: "rectangle.stack.fill") }
                .tag(2)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(3)
        }
        .fullScreenCover(isPresented: $showActiveSession) {
            ActiveSessionView(onClose: {
                controller.stopSession()
                showActiveSession = false
            })
        }
    }
}
