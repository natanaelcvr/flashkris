import SwiftUI
import SwiftData

@main
struct FlashkrisApp: App {
    @State private var studyController = VoiceStudyController()
    @State private var syncCoordinator = SyncCoordinator()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(studyController)
                .environment(syncCoordinator)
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
