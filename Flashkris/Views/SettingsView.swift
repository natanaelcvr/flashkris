import AVFoundation
import SwiftUI
import SwiftData
import FlashkrisCore

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settingsList: [UserSettingsModel]

    @State private var apiTokenInput: String = ""
    @State private var connectionStatus: String?

    private var settings: UserSettingsModel {
        settingsList.first ?? DeckImporter.ensureSettings(in: modelContext)
    }

    private var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix("en") }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Daily Goal") {
                    Stepper(
                        "Daily target: \(settings.dailyGoalCards) cards",
                        value: Binding(
                            get: { settings.dailyGoalCards },
                            set: { settings.dailyGoalCards = $0; try? modelContext.save() }
                        ),
                        in: 5...500,
                        step: 5
                    )
                    Stepper(
                        "New cards/day: \(settings.dailyNewCardsLimit)",
                        value: Binding(
                            get: { settings.dailyNewCardsLimit },
                            set: { settings.dailyNewCardsLimit = $0; try? modelContext.save() }
                        ),
                        in: 0...200,
                        step: 5
                    )
                }

                Section("Voice (Native iOS English)") {
                    VStack(alignment: .leading) {
                        Text("Speech rate: \(String(format: "%.2f", settings.speechRate))")
                        Slider(
                            value: Binding(
                                get: { settings.speechRate },
                                set: { settings.speechRate = $0; try? modelContext.save() }
                            ),
                            in: 0.35...0.65,
                            step: 0.02
                        )
                    }

                    Picker("Voice", selection: Binding(
                        get: { settings.voiceIdentifier ?? "" },
                        set: { settings.voiceIdentifier = $0.isEmpty ? nil : $0; try? modelContext.save() }
                    )) {
                        Text("Auto (Best Premium/Enhanced)").tag("")
                        ForEach(englishVoices, id: \.identifier) { voice in
                            Text("\(voice.name) (\(voice.language))")
                                .tag(voice.identifier)
                        }
                    }
                }

                Section("TVBox Homelab Sync (Tailscale)") {
                    TextField("http://100.x.y.z:8080", text: Binding(
                        get: { settings.serverURL },
                        set: { settings.serverURL = $0; try? modelContext.save() }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                    SecureField("API Bearer Token (Keychain)", text: $apiTokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save Token to Keychain") {
                        do {
                            try KeychainTokenStore.save(token: apiTokenInput)
                            connectionStatus = "Token saved securely in Keychain."
                        } catch {
                            connectionStatus = "Keychain error: \(error.localizedDescription)"
                        }
                    }
                    .disabled(apiTokenInput.isEmpty)

                    Button("Test Connection") {
                        Task { await testConnection() }
                    }
                    .disabled(settings.serverURL.isEmpty)

                    if let connectionStatus {
                        Text(connectionStatus).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                apiTokenInput = KeychainTokenStore.load() ?? ""
            }
        }
    }

    private func testConnection() async {
        do {
            let token = KeychainTokenStore.load() ?? apiTokenInput
            let client = try SyncClient(baseURLString: settings.serverURL, apiToken: token)
            let ok = try await client.healthCheck()
            if ok {
                _ = try await client.listDecks()
                connectionStatus = "Connected & authenticated with TVBox!"
            } else {
                connectionStatus = "TVBox reachable but /healthz failed."
            }
        } catch {
            connectionStatus = "Connection failed: \(error.localizedDescription)"
        }
    }
}
