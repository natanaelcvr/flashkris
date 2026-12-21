import AVFoundation
import SwiftUI
import SwiftData
import FlashkrisCore

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var settingsList: [UserSettingsModel]

    @State private var audioTester = SettingsAudioTester()

    var body: some View {
        NavigationStack {
            Group {
                if let settings = settingsList.first {
                    SettingsFormContent(
                        settings: settings,
                        audioTester: audioTester
                    )
                } else {
                    ProgressView("Loading settings…")
                }
            }
            .navigationTitle("Settings")
            .task {
                _ = DeckImporter.ensureSettings(in: modelContext)
                audioTester.refreshInstalledVoices()
            }
            .onDisappear {
                audioTester.stopVoicePreview()
                #if DEBUG
                audioTester.stopMicTest()
                #endif
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    audioTester.refreshInstalledVoices()
                }
            }
        }
    }
}
