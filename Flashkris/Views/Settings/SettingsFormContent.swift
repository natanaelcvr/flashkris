import AVFoundation
import SwiftUI
import SwiftData
import FlashkrisCore

struct SettingsFormContent: View {
    private enum SyncField: Hashable {
        case serverURL
        case apiToken
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(SyncCoordinator.self) private var syncCoordinator
    @Environment(VoiceStudyController.self) private var voiceController

    @Bindable var settings: UserSettingsModel
    let audioTester: SettingsAudioTester

    @State private var apiTokenInput: String = ""
    @State private var connectionStatus: String?
    @State private var speechRatePercent: Int = 100
    @State private var selectedVoiceTag: String = ""
    #if DEBUG
    @State private var simulateCarPlay: Bool = false
    #endif
    @FocusState private var focusedField: SyncField?

    private var formattedRatePercent: String {
        if speechRatePercent == 100 {
            return "100% (Normal)"
        }
        let delta = speechRatePercent - 100
        let sign = delta > 0 ? "+" : ""
        return "\(speechRatePercent)% (\(sign)\(delta)%)"
    }

    var body: some View {
        Form {
            Section("Daily Goal") {
                Stepper(
                    "Daily target: \(settings.dailyGoalCards) cards",
                    value: $settings.dailyGoalCards,
                    in: 5...500,
                    step: 5
                )

                Stepper(
                    "New cards/day: \(settings.dailyNewCardsLimit)",
                    value: $settings.dailyNewCardsLimit,
                    in: 0...200,
                    step: 5
                )
            }

            Section {
                Stepper(
                    "Speech rate: \(formattedRatePercent)",
                    value: $speechRatePercent,
                    in: SpeechSynthesizerService.minRatePercent...SpeechSynthesizerService.maxRatePercent,
                    step: SpeechSynthesizerService.ratePercentStep
                )

                Picker("Voice", selection: $selectedVoiceTag) {
                    Text("Auto (Best Premium/Enhanced)").tag("")
                    ForEach(audioTester.installedQualityVoices, id: \.identifier) { voice in
                        Text("\(voice.name) — \(SpeechSynthesizerService.qualityLabel(for: voice.quality)) (\(voice.language))")
                            .tag(voice.identifier)
                    }
                }

                Button(action: togglePreview) {
                    Label(
                        audioTester.isPreviewingVoice ? "Stop Preview" : "Preview Voice",
                        systemImage: audioTester.isPreviewingVoice ? "stop.circle.fill" : "speaker.wave.2.fill"
                    )
                }
            } header: {
                Text("Voice (Premium & Enhanced English)")
            } footer: {
                if audioTester.installedQualityVoices.isEmpty {
                    Text("No Enhanced or Premium English voices installed on this device yet. Download voices such as Zoe (Premium) in iOS Settings › Accessibility › Spoken Content › Voices › English.")
                } else {
                    Text("Showing \(audioTester.installedQualityVoices.count) installed Enhanced/Premium English voice(s). Preview uses the selected voice and speech rate.")
                }
            }

            Section {
                TextField("http://100.x.y.z:8080", text: $settings.serverURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.next)
                    .focused($focusedField, equals: .serverURL)
                    .onSubmit { focusedField = .apiToken }

                SecureField("API Bearer Token (Keychain)", text: $apiTokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.oneTimeCode)
                    .submitLabel(.done)
                    .focused($focusedField, equals: .apiToken)
                    .onSubmit { saveToken() }

                Button("Save Token to Keychain", action: saveToken)
                    .disabled(apiTokenInput.isEmpty)

                Button("Test Connection", action: runConnectionTest)
                    .disabled(settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let lastSyncedAt = syncCoordinator.lastSyncedAt {
                    LabeledContent("Last synced") {
                        Text(lastSyncedAt, format: .dateTime.month().day().hour().minute())
                            .foregroundStyle(.secondary)
                    }
                }

                if let connectionStatus {
                    Text(connectionStatus)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("TVBox Homelab Sync (Tailscale)")
            }

            #if DEBUG
            Section {
                Toggle("Simulate CarPlay Mode", isOn: $simulateCarPlay)

                Button(action: audioTester.toggleMicTest) {
                    HStack {
                        Label(
                            audioTester.isTestingMic ? "Stop Microphone Test" : "Test Microphone & Voice",
                            systemImage: audioTester.isTestingMic ? "stop.circle.fill" : "mic.fill"
                        )
                        Spacer()
                        if audioTester.isTestingMic {
                            ProgressView(value: Double(audioTester.micTestLevel), total: 1.0)
                                .frame(width: 72)
                                .tint(FlashkrisTheme.Colors.correct)
                        }
                    }
                }

                if !audioTester.micTestTranscript.isEmpty {
                    Text("Heard: \"\(audioTester.micTestTranscript)\"")
                        .font(.footnote)
                }

                if let micTestResult = audioTester.micTestResult {
                    Text(micTestResult)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Developer Testing")
            } footer: {
                Text("Speech recognizer: \(audioTester.recognizerDiagnosticSummary). Say A–F, \"repeat\", \"skip\", \"explain\", \"pause\", \"resume\", \"exit\", or \"close\".")
            }
            #endif
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            syncLocalControlsFromModel()
        }
        .onChange(of: settings.dailyGoalCards) { _, _ in
            saveAndMarkDirty()
        }
        .onChange(of: settings.dailyNewCardsLimit) { _, _ in
            saveAndMarkDirty()
        }
        .onChange(of: settings.serverURL) { _, _ in
            try? modelContext.save()
        }
        .onChange(of: speechRatePercent) { _, newPercent in
            let targetRate = SpeechSynthesizerService.speechRate(forPercentage: newPercent)
            guard SpeechSynthesizerService.ratePercentage(for: settings.speechRate) != newPercent else { return }
            audioTester.stopVoicePreview()
            settings.speechRate = targetRate
            saveAndMarkDirty()
        }
        .onChange(of: selectedVoiceTag) { _, newTag in
            let normalized = newTag.isEmpty ? nil : newTag
            guard settings.voiceIdentifier != normalized else { return }
            audioTester.stopVoicePreview()
            settings.voiceIdentifier = normalized
            saveAndMarkDirty()
        }
        .onChange(of: audioTester.installedQualityVoices) { _, _ in
            syncSelectedVoiceTag()
        }
        #if DEBUG
        .onChange(of: simulateCarPlay) { _, enabled in
            guard voiceController.isDebugSimulateCarPlayEnabled != enabled else { return }
            voiceController.setDebugSimulateCarPlay(enabled)
        }
        #endif
    }

    private func syncLocalControlsFromModel() {
        apiTokenInput = KeychainTokenStore.load() ?? ""
        speechRatePercent = SpeechSynthesizerService.ratePercentage(for: settings.speechRate)
        syncSelectedVoiceTag()
        #if DEBUG
        simulateCarPlay = voiceController.isDebugSimulateCarPlayEnabled
        #endif
    }

    private func syncSelectedVoiceTag() {
        if let id = settings.voiceIdentifier,
           audioTester.installedQualityVoices.contains(where: { $0.identifier == id }) {
            selectedVoiceTag = id
        } else {
            selectedVoiceTag = ""
        }
    }

    private func togglePreview() {
        audioTester.toggleVoicePreview(
            rate: Float(settings.speechRate),
            voiceIdentifier: settings.voiceIdentifier
        )
    }

    private func saveToken() {
        focusedField = nil
        do {
            try KeychainTokenStore.save(token: apiTokenInput)
            connectionStatus = "Token saved securely in Keychain."
        } catch {
            connectionStatus = "Keychain error: \(error.localizedDescription)"
        }
    }

    private func runConnectionTest() {
        focusedField = nil
        Task { await testConnection() }
    }

    private func saveAndMarkDirty() {
        settings.markDirty()
        try? modelContext.save()
        Task {
            await syncCoordinator.sync(modelContext: modelContext, silent: true)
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
            connectionStatus = SyncCoordinator.userMessage(for: error)
        }
    }
}
