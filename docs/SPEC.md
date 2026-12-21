# Flashkris — Product & Technical Specification

## Baseline Constraints

| Item | Decision |
|---|---|
| Device | iPhone 14, iOS 26 |
| Build | Mac M1 + Xcode, **free Apple ID** (7-day re-sign cycle; reinstalling over existing build keeps SwiftData storage) |
| CarPlay | **Audio-only** (no CarPlay UI screen, which requires a paid account & Apple entitlement). App runs on iPhone; audio and microphone route through CarPlay. |
| Session Start | User opens the app and taps **Start** before driving |
| Language | 100% English (questions, choices, spoken commands, feedback) |
| Content | Mehlman Medical flashcards (personal use only, never committed to Git). Exact file format TBD. |
| TTS | Native iOS `AVSpeechSynthesizer` (English Enhanced/Premium voice). `llama-voice.cpp` is **not** used. |
| STT | Native on-device `SFSpeechRecognizer` (`en-US`, `requiresOnDeviceRecognition = true`), constrained via `contextualStrings`. |

## Voice Study Loop

```mermaid
stateDiagram-v2
    [*] --> ReadingQuestion
    ReadingQuestion --> ReadingChoices: TTS finishes question
    ReadingChoices --> Listening: TTS finishes A..E
    Listening --> Validating: Letter A-E recognized
    Listening --> ReadingQuestion: "repeat"
    Listening --> Revealing: "skip" / "I don't know" (counts as wrong)
    Listening --> RepeatingChoices: 8 s silence (1st time)
    RepeatingChoices --> Listening
    Listening --> Paused: 8 s silence (2nd time, no error) / "pause" / "stop"
    Validating --> Revealing: "Correct" / "Wrong, the answer is X..."
    Revealing --> Explaining: "explain" (if explanation exists)
    Revealing --> ReadingQuestion: Next card (after brief pause)
    Explaining --> ReadingQuestion: Next card
    Paused --> [*]: Progress saved locally
```

### Audio Safety Details
- Microphone is active **only** in the `Listening` (and post-answer/post-reveal) windows to prevent hearing the app's own TTS.
- Supports both **MCQ (`A`–`F`)** and **Open cards** (`"reveal"` / `"answer"` to hear the short back, optional `"explain"`, then `"got it"` / `"correct"` or `"missed"` / `"wrong"`).
- `SpeechTextNormalizer` cleans medical/Anki TTS artifacts (`-->`, `HY`, `t(9;22)`, etc.) only for `AVSpeechSynthesizer` playback while displaying original text on screen.
- If a card includes a `question_image` / `question_images`, it is shown below the question in both Standard and CarPlay modes until `"reveal"` or answer is submitted.
- If a card includes `answer_image` / `answer_images`, it is shown in Standard mode below the answer once revealed.
- Reaching the daily card goal triggers a spoken `"Daily goal reached!"` confirmation.

## Study & Spaced Repetition

- **Scope selection:**
  - Single category (leaf or intermediate level of the deck hierarchy)
  - Category hierarchy group (e.g., `Internal Medicine > Cardiology`)
  - Custom saved presets combining multiple categories (e.g., `"Cardio + Renal"`)
  - All cards (random)
  - Most-missed cards (launched directly from the Reports tab)
- **Queue construction:** Due reviews first, then new cards up to the daily new limit, shuffled inside each bucket.
- **Algorithm:** FSRS-6 (`swift-fsrs`, `FSRSDefaults.defaultWv6`).
  - Correct → `.good` (rating 3)
  - Wrong or Skip → `.again` (rating 1)
  - Wrong cards are also re-inserted into the current session **3 to 5 cards later**.
- **Daily goal:** Number of cards answered per day + consecutive-day streak.

## v1 Reports

1. **Today panel:** Answered / daily goal, accuracy %, current streak.
2. **30-day history:** Daily cards answered and daily accuracy %.
3. **Accuracy by category:** Sorted worst-first to highlight weak areas.
4. **Most-missed cards:** Ranked by misses/lapses, with one-tap "Practice Missed" session launcher.

## Offline-First Sync Architecture

- **Primary storage:** Local SwiftData store on iPhone (works 100% offline while driving).
- **Sync backend:** Rust (`axum 0.8`) + SQLite container on TVBox M96 Max (`homelab/services/flashkris-sync`), accessible only over Tailscale (`HTTP` + `Authorization: Bearer <token>` stored in iOS Keychain).
- **Fallback import:** Local `deck.json` import via iOS Files app (`fileImporter`).
- **Sync semantics:**
  - Review logs: append-only, idempotent by client UUID.
  - FSRS card states, custom groups, and user settings: last-write-wins (LWW) by ISO-8601 `updated_at`.
  - Decks: pushed from Mac M1 to TVBox (`PUT /v1/decks/{id}`), pulled by iPhone when `version` or `updated_at` changes.

## Pending Items

- [ ] Inspect the actual Mehlman Medical file format and implement the parser in `tools/converter/`.
- [ ] Verify CarPlay audio routing and navigation-prompt interruption handling on the iPhone 14.
