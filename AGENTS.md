# AGENTS.md — Flashkris iOS

This repository is the starter scaffold for **Flashkris**, a hands-free English voice flashcards iOS app built for driving with CarPlay audio. It was designed in an architectural interview and handed off for development on a **Mac M1** with **Xcode**.

Read `docs/SPEC.md` and `docs/API_CONTRACT.md` before making architectural changes.

## Hard Constraints (Do Not Violate)

1. **Target device & OS:** iPhone 14 running **iOS 26**, Swift 6, SwiftUI + SwiftData.
2. **Free Apple ID only:**
   - **No CarPlay UI entitlement** (`com.apple.developer.carplay-*`). Do not add CarPlay scenes or templates.
   - **No CloudKit / iCloud sync capability.** Progress syncs with the user's TVBox (`homelab/services/flashkris-sync`) over Tailscale.
   - **No Siri App Intents** requested for v1 — the user starts sessions by tapping **Start** in the app before driving.
3. **100% English content & voice UX:**
   - TTS: Native iOS `AVSpeechSynthesizer` (preferring installed English Enhanced/Premium voices). Do **not** integrate external TTS servers or `llama-voice.cpp`.
   - STT: Native on-device `SFSpeechRecognizer` (`en-US`, `requiresOnDeviceRecognition = true`) with `contextualStrings` narrowed to letters `A`–`E` and commands.
   - **Half-duplex mic discipline:** The microphone/recognizer MUST ONLY be active during the listening window (never while `AVSpeechSynthesizer` is speaking) to avoid self-triggering in a car cabin.
4. **Answer & Voice Loop Rules:**
   - Answers are **letter-only (`A`–`E`)**.
   - Supported voice commands: `"repeat"`, `"skip"` / `"I don't know"` (counts as wrong, reveals answer), `"pause"` / `"stop"` (ends session and saves), `"explain"` (reads card explanation if present).
   - Silence timeout: Wait **8 seconds** after reading choices. If silent, repeat choices **once**; after another **8 seconds** of silence, pause the session (**does not** count as wrong).
   - Daily goal: Card count per day + streak + spoken `"Daily goal reached!"` announcement upon reaching the goal.
5. **Spaced Repetition (FSRS-6):**
   - Uses `open-spaced-repetition/swift-fsrs` (`>= 6.0.0`, `FSRSDefaults.defaultWv6`).
   - Correct = `.good` (rating 3), Wrong / Skip = `.again` (rating 1).
   - Wrong cards are also re-queued **in the same session** 3 to 5 cards later.
   - Queue order: Due reviews first, then new cards up to daily new limit, shuffled within each bucket, filtered by chosen scope (single category, hierarchy prefix, custom group preset, most-missed cards, or all).
6. **Offline-First & Security:**
   - The app MUST work completely offline while driving.
   - Never store the TVBox API token in `UserDefaults` — always use `KeychainTokenStore`.
   - Never commit personal study decks (Mehlman Medical files) into this repository — `data/` and `*.pdf` are gitignored.

## Development Workflow on Mac M1

1. Keep pure domain logic (scheduling, voice parsing, analytics, DTOs, sync client) inside `Packages/FlashkrisCore` and verify with `swift test` (TDD).
2. Keep `Flashkris/` focused on SwiftUI views, SwiftData persistence, `AVAudioSession`/`AVSpeechSynthesizer`/`SFSpeechRecognizer`, and Keychain integration.
3. Regenerate the Xcode project whenever files or settings change:
   ```bash
   xcodegen generate
   ```

## Suggested Next Milestones for Mac Agents

- [ ] **Milestone 1 — Build & Test Baseline:** Run `swift test` in `Packages/FlashkrisCore`, run `xcodegen generate`, fix any Swift 6 / iOS 26 SDK compiler warnings in Xcode.
- [ ] **Milestone 2 — Real CarPlay Audio Testing:** Test `AVAudioSession` routing (`.playAndRecord`, `.allowBluetooth`, `.allowBluetoothA2DP`, `.spokenAudio`) on iPhone 14 connected to CarPlay; verify echo avoidance and interruption handling (`AVAudioSession.interruptionNotification`, e.g., incoming calls or Maps navigation prompts).
- [ ] **Milestone 3 — Full Sync Orchestration:** Wire `SyncCoordinator` between SwiftData (`DeckModel`, `CardModel`, `CardStateModel`, `ReviewLogModel`, `CategoryGroupModel`, `UserSettingsModel`) and `SyncClient` (push unsynced review logs, merge pulled states/groups/decks, automatic sync on app foreground + manual trigger).
- [ ] **Milestone 4 — Reports & Group Management Polish:** Verify Swift Charts 30-day accuracy/volume graph, worst-first category accuracy table, and "Practice Most-Missed" flow end-to-end.
- [ ] **Milestone 5 — Mehlman Medical Converter:** Once the user provides sample Mehlman files, implement the parser under `tools/converter/` outputting valid `deck.json` matching `docs/schemas/deck.schema.json`.
