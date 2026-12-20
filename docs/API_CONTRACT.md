# Flashkris Sync API Contract (v1)

Shared authoritative contract between:
- **Server:** `homelab/services/flashkris-sync` (Rust / Axum + SQLite)
- **Client:** `flashkris/Packages/FlashkrisCore/Sources/FlashkrisCore/Sync/SyncClient.swift`
- **Tooling:** `flashkris/tools/converter/validate_deck.py`

## Transport & Auth

- **Base URL:** `http://<TAILSCALE_IP>:8080` (encrypted at network layer by Tailscale WireGuard).
- **Authentication:** All `/v1/*` endpoints require header:
  ```http
  Authorization: Bearer <FLASHKRIS_API_TOKEN>
  ```
- **iOS ATS Note:** Because iOS App Transport Security blocks cleartext HTTP by default, `Flashkris/Resources/Info.plist` enables `NSAllowsArbitraryLoads` (or `NSExceptionDomains` if you prefer MagicDNS hostname) for personal Tailscale usage. Never point the app to a public untrusted HTTP endpoint.

## Response Envelope

Success:
```json
{
  "success": true,
  "data": { }
}
```

Error:
```json
{
  "success": false,
  "error": "Human-readable error message"
}
```

## Endpoints

### `GET /healthz` (unauthenticated)
Returns `200 OK`:
```json
{ "status": "ok" }
```

### `GET /v1/decks`
Returns `ApiEnvelope<[DeckSummary]>`:
```json
{
  "success": true,
  "data": [
    {
      "id": "sample-usmle",
      "name": "Sample USMLE High-Yield",
      "description": "Starter deck",
      "language": "en-US",
      "version": 1,
      "card_count": 5,
      "updated_at": "2026-12-20T12:00:00Z"
    }
  ]
}
```

### `GET /v1/decks/{id}`
Returns `ApiEnvelope<DeckPayload>` matching `docs/schemas/deck.schema.json`.

### `PUT /v1/decks/{id}`
Body: `DeckPayload` (`id` must match path `{id}`). Replaces deck metadata and cards atomically while preserving existing `review_logs` and `card_states` keyed by `card_id`.
Returns `200 OK` with `ApiEnvelope<DeckSummary>`.

### `DELETE /v1/decks/{id}`
Deletes deck and its cards. Returns `204 No Content`.

### `GET /v1/groups?include_deleted=false`
Returns `ApiEnvelope<[CategoryGroupDto]>`.

### `PUT /v1/groups/{id}`
Body: `CategoryGroupDto`:
```json
{
  "id": "group-cardio-renal",
  "name": "Cardio + Renal",
  "category_prefixes": [
    ["Internal Medicine", "Cardiology"],
    ["Internal Medicine", "Renal"]
  ],
  "updated_at": "2026-12-20T12:00:00Z",
  "deleted": false
}
```
LWW by `updated_at`.

### `DELETE /v1/groups/{id}`
Soft-deletes group (`deleted = true`). Returns `204 No Content`.

### `POST /v1/sync/reviews`
Idempotent push of client-generated review logs and latest FSRS card states.
Body:
```json
{
  "reviews": [
    {
      "id": "uuid-v4",
      "card_id": "cardio-001",
      "deck_id": "sample-usmle",
      "category_path": ["Internal Medicine", "Cardiology", "Arrhythmias"],
      "reviewed_at": "2026-12-20T12:00:00Z",
      "selected_letter": "A",
      "is_correct": true,
      "was_skipped": false,
      "fsrs_rating": 3,
      "response_time_ms": 2800
    }
  ],
  "card_states": [
    {
      "card_id": "cardio-001",
      "due": "2026-12-24T12:00:00Z",
      "stability": 3.2,
      "difficulty": 5.1,
      "elapsed_days": 0,
      "scheduled_days": 4,
      "learning_steps": 0,
      "reps": 1,
      "lapses": 0,
      "state": 2,
      "last_review": "2026-12-20T12:00:00Z",
      "updated_at": "2026-12-20T12:00:00Z"
    }
  ]
}
```
Returns `ApiEnvelope<SyncReviewsResponse>`:
```json
{
  "success": true,
  "data": {
    "reviews_inserted": 1,
    "reviews_duplicate": 0,
    "card_states_upserted": 1,
    "server_time": "2026-12-20T12:00:05Z"
  }
}
```

### `GET /v1/sync/state?since=<ISO8601>`
Pulls review logs (`received_at > since`), card states (`updated_at > since`), all groups (including tombstones), and settings. Omit `since` for full initial hydration after reinstalling the app.

### `PUT /v1/sync/settings`
Body: `UserSettingsDto` (`daily_goal_cards`, `daily_new_cards_limit`, `speech_rate`, `voice_identifier`, `updated_at`). LWW by `updated_at`.

### `GET /v1/stats/summary`
Returns total decks, cards, reviews, correct reviews, and overall accuracy percentage.
