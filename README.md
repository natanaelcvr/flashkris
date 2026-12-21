# Flashkris

Hands-free voice flashcards app for **iPhone 14 (iOS 26)** designed for studying while driving via **CarPlay audio**.

> **Note on CarPlay:** Built for a **free Apple ID** (no paid Apple Developer Program). Because CarPlay screen apps require an Apple-approved entitlement, Flashkris runs on the iPhone and routes TTS output and microphone input through CarPlay as an audio/voice session.

## Architecture

```text
Mac M1 (converter tool) --PUT /v1/decks/{id}--> TVBox RK3318 (homelab: Rust + SQLite over Tailscale)
                                                        ^
                                                        | Offline-first HTTP sync + Bearer token
                                                        v
iPhone 14 (Flashkris: SwiftUI + SwiftData + FSRS-6) <== Audio/Mic ==> CarPlay
```

- **Backend repo:** [`natanaelcvr/homelab`](https://github.com/natanaelcvr/homelab) (`services/flashkris-sync`)
- **App repo:** `flashkris` (this repository)

## Repository Layout

```text
flashkris/
├── AGENTS.md                        # Handoff instructions & milestones for coding agents on Mac
├── project.yml                      # XcodeGen spec to generate Flashkris.xcodeproj cleanly
├── docs/
│   ├── SPEC.md                      # Complete agreed product & technical specification
│   ├── API_CONTRACT.md              # Sync & Deck HTTP API contract (shared with homelab)
│   └── schemas/
│       └── deck.schema.json         # Authoritative JSON Schema for deck.json
├── Packages/
│   └── FlashkrisCore/               # Platform-independent Swift Package (DTOs, FSRS-6, parser, queue, analytics, sync client + unit tests)
├── Flashkris/                       # iOS 26 SwiftUI + SwiftData + AVFoundation/Speech app
│   ├── App/
│   ├── Persistence/
│   ├── Audio/
│   ├── Security/
│   ├── Views/
│   └── Resources/
└── tools/
    └── converter/                   # Deck validator, TVBox uploader, sample deck, Mehlman converter starter
```

## Getting Started on Mac M1

### 1. Run core unit tests (no Xcode UI required)

```bash
cd Packages/FlashkrisCore
swift test
```

### 2. Generate the Xcode project & run on iPhone 14

```bash
brew install xcodegen
xcodegen generate
open Flashkris.xcodeproj
```

Inside Xcode:
1. Select the **Flashkris** target → **Signing & Capabilities** → pick your **Personal Team** (free Apple ID).
2. If your bundle ID is already taken, change `com.natanaelcvr.flashkris` in `project.yml` and regenerate.
3. Connect your iPhone 14 via USB, select it as the run destination, and press **Cmd + R**.
   *(Free Apple ID builds expire after 7 days; re-run from Xcode to refresh without losing SwiftData progress.)*
4. On iPhone: **Settings → Accessibility → Spoken Content → Voices → English** and download an **Enhanced** or **Premium** voice for much better TTS quality.

### 3. Test with a converted deck

You can either:
- Import a validated `deck.json` (for example `data/mehlman-gen-path-test20.json`) via the iPhone **Files** app inside the **Decks** tab, or
- Upload it to your TVBox homelab server:
  ```bash
  python3 tools/converter/validate_deck.py data/mehlman-gen-path-test20.json \
    --upload http://<TAILSCALE_IP>:8080 --token "$FLASHKRIS_API_TOKEN"
  ```
