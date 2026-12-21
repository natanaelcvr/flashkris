# Flashkris Sync Backend (`flashkris-sync`) — Especificação Técnica

## 1. Contexto e Arquitetura

- **Serviço:** `homelab/services/flashkris-sync`
- **Hardware alvo:** TVBox (ARM64, ex.: RK3318 / M96 Max) rodando container Docker na rede privada Tailscale.
- **Stack sugerida:** Rust (edition 2021/2024), `axum 0.8`, `tokio`, `serde` / `serde_json`, `sqlx` (SQLite) ou `rusqlite` + `chrono` (RFC 3339 / ISO-8601 UTC).
- **Clientes:**
  1. **App iOS (`Flashkris`):** roda offline no iPhone 14 e sincroniza em foreground/fim de sessão via HTTP sobre Tailscale (`SyncClient.swift`).
  2. **Conversor/Uploader no Mac (`tools/converter/validate_deck.py`):** envia decks via `PUT /v1/decks/{id}`.

---

## 2. Requisitos Críticos de Infraestrutura e HTTP

### 2.1. Autenticação e Envelope Padrão
- Todas as rotas `/v1/*` exigem header:
  ```http
  Authorization: Bearer <FLASHKRIS_API_TOKEN>
  ```
- Token ausente ou inválido → **HTTP `401 Unauthorized`** com envelope JSON:
  ```json
  { "success": false, "data": null, "error": "Unauthorized" }
  ```
- `GET /healthz` **não** exige autenticação e retorna `200 OK`:
  ```json
  { "status": "ok" }
  ```
- Todas as respostas `/v1/*` (exceto `204 No Content`) usam `ApiEnvelope<T>`:
  ```json
  { "success": true, "data": { ... }, "error": null }
  ```
  *(Em erro, `"success": false`, `"data": null`, `"error": "mensagem legível"`.)*

### 2.2. Limite de Payload (`DefaultBodyLimit` do Axum) e Compressão de Imagens
- Cards com imagem (`question_image` / `question_images`) embutem PNG/JPEG em base64/Data URI dentro do JSON do deck.
- Decks como **Dermatology** possuem 127 cards com imagem (totalizando ~39 MB sem compressão, ou ~4–6 MB após compressão).
- **Obrigatório:** configurar `DefaultBodyLimit::max(64 * 1024 * 1024)` (64 MiB) no router ou na rota `PUT /v1/decks/{id}` (e garantir o mesmo no proxy reverso, se houver).
- **Script de compressão reutilizável:** o repositório `flashkris` fornece [`tools/converter/compress_images.py`](../../tools/converter/compress_images.py), que pode ser invocado pelo backend no `PUT /v1/decks/{id}` (ou em pipeline de ingestão) para normalizar/comprimir imagens grandes com perda mínima de qualidade (`--max-dim 1280 --quality 85`, mantendo proporção e convertendo apenas se reduzir tamanho). Ele usa `Pillow` (recomendado no Docker Linux/ARM64 da TVBox) ou `ffmpeg` como fallback.

### 2.3. Variáveis de Ambiente
- `FLASHKRIS_API_TOKEN` — segredo Bearer obrigatório no startup.
- `DATABASE_URL` (ou `FLASHKRIS_DB_PATH`) — caminho do arquivo SQLite persistido em volume Docker.
- `PORT` — padrão `8080`, bind em `0.0.0.0:8080`.

---

## 3. Modelo de Dados Atualizado (Cards Abertos, MCQ `A–F` e Imagens)

O formato de `deck.json` (`DeckPayload`) evoluiu para suportar:
1. **Cards abertos (`"card_type": "open"`):** sem alternativas (`choices: []`, `correct_letter: null`), com resposta curta em `answer` e explicação opcional em `explanation`.
2. **Cards múltipla escolha (`"card_type": "mcq"`):** de **2 a 6** alternativas (`A`–`F`, incluindo `F`) e `correct_letter` em `"A".."F"`.
3. **Imagens na pergunta (`question_image` / `question_images`) e na resposta (`answer_image` / `answer_images`):** strings opcionais com base64 ou `data:image/...;base64,...` (suportando carrossel no app).

### Estrutura `DeckPayload` (`PUT` e `GET /v1/decks/{id}`)
```json
{
  "id": "mehlman-gen-path-test20",
  "name": "Mehlman Gen Path (Test 20)",
  "description": "Optional description",
  "language": "en-US",
  "version": 1,
  "updated_at": "2026-12-20T15:50:00Z",
  "cards": [
    {
      "id": "mehlman-genpath-1738599911980",
      "card_type": "open",
      "category_path": ["Pathology", "General Pathology", "Neoplasia & Oncogenes"],
      "question": "Patient has high myelocytes... Diagnosis?",
      "question_image": "data:image/jpeg;base64,/9j/4AAQ...",
      "question_images": ["data:image/jpeg;base64,/9j/4AAQ..."],
      "choices": [],
      "correct_letter": null,
      "answer": "Chronic myelogenous leukemia (CML).",
      "answer_image": null,
      "answer_images": [],
      "answer_table": null,
      "explanation": "t(9;22) translocation...",
      "tags": ["hematology", "cml", "image"]
    },
    {
      "id": "mehlman-genpath-1738537927838",
      "card_type": "mcq",
      "category_path": ["Pathology", "General Pathology", "Cell Injury & Death"],
      "question": "Regarding cell injury, which of the following is irreversible:",
      "question_image": null,
      "choices": [
        { "letter": "A", "text": "Blunting of microvilli." },
        { "letter": "B", "text": "Cellular / mitochondrial swelling." },
        { "letter": "C", "text": "Cellular blebbing." },
        { "letter": "D", "text": "Decrease in intracellular ATP concentrations." },
        { "letter": "E", "text": "Disaggregation of ribosomes." },
        { "letter": "F", "text": "Disruption of plasma membrane / increased membrane permeability / cell lysis." }
      ],
      "correct_letter": "F",
      "answer": null,
      "explanation": null,
      "tags": ["cell-injury", "irreversible"]
    }
  ]
}
```

### Regras de validação em `PUT /v1/decks/{id}`
- `{id}` da URL deve ser igual a `payload.id` (`^[a-zA-Z0-9._-]+$`).
- `cards` não pode ser vazio; `card.id` único dentro do deck; `category_path` não vazio; `question` não vazio.
- Se `card_type` vier omitido, inferir `"open"` quando `choices` for vazio/omitido e `"mcq"` caso contrário.
- Se `card_type == "open"`:
  - `choices` deve ser vazio (`[]`).
  - `answer` deve ser string não-vazia.
  - `correct_letter` deve ser `null` / ausente.
- Se `card_type == "mcq"`:
  - `choices.len()` entre **2 e 6**.
  - `letter` em `{"A", "B", "C", "D", "E", "F"}` sem duplicatas.
  - `correct_letter` obrigatório e presente entre as letras de `choices`.
- Se `question_image` / `answer_image` presente e não-nulo: string não-vazia (base64 ou `data:image/...;base64,...`).
- Se `question_images` / `answer_images` presente: array de strings não-vazias (para cards com 2+ imagens exibidas em carrossel no app; pode coexistir com `question_image` / `answer_image`).
- Campos opcionais no JSON de entrada (`description`, `language`, `version`, `updated_at`, `choices`, `tags`, `question_image`, `question_images`, `answer`, `answer_image`, `answer_images`, `answer_table`, `explanation`, `correct_letter`, `card_type`) devem usar `#[serde(default)]` quando aplicável para compatibilidade retroativa.

---

## 4. Contrato Completo dos Endpoints

### 4.1. `GET /healthz`
- Sem auth. Retorna `200 OK`: `{ "status": "ok" }`.

### 4.2. `GET /v1/decks`
- Retorna `ApiEnvelope<Vec<DeckSummaryDto>>`:
  - `id`, `name`, `description`, `language`, `version`, `card_count`, `updated_at`.

### 4.3. `GET /v1/decks/{id}`
- Retorna `ApiEnvelope<DeckPayload>` (com todos os campos de cada card, incluindo `card_type`, `question_image`, `question_images`, `choices`, `correct_letter`, `answer`, `answer_image`, `answer_images`, `answer_table`, `explanation`, `tags`).
- `404 Not Found` se o deck não existir.

### 4.4. `PUT /v1/decks/{id}`
- Valida o payload conforme seção 3.
- Em transação SQLite atômica:
  - Faz upsert do registro em `decks` (se `updated_at` omitido, usar timestamp UTC atual; se `version` omitido, `1`).
  - Apaga apenas os cards antigos desse `deck_id` na tabela `cards` e insere os novos cards.
  - **NUNCA apagar `card_states` ou `review_logs`** ao atualizar um deck: o histórico FSRS é preservado pelo `card_id` estável.
- Retorna `200 OK` com `ApiEnvelope<DeckSummaryDto>`.

### 4.5. `DELETE /v1/decks/{id}`
- Remove o deck e seus cards (`cards` com `deck_id`). Retorna `204 No Content` (ou `404` se inexistente — preferir idempotente `204`).

### 4.6. `GET /v1/groups?include_deleted=false`
- Query param opcional `include_deleted` (padrão `false`).
- Retorna `ApiEnvelope<Vec<CategoryGroupDto>>`:
  - `id`, `name`, `category_prefixes: Vec<Vec<String>>`, `updated_at`, `deleted: bool`.

### 4.7. `PUT /v1/groups/{id}`
- Body: `CategoryGroupDto` (`id` deve bater com path `{id}`).
- Semântica **Last-Write-Wins (LWW)** por `updated_at`:
  - Se já existir grupo com `id` e `existing.updated_at > incoming.updated_at`, manter o existente; caso contrário, atualizar.
- Retorna `200 OK` com `ApiEnvelope<CategoryGroupDto>` contendo o estado vencedor persistido.

### 4.8. `DELETE /v1/groups/{id}`
- Soft-delete (tombstone): marca `deleted = true` e atualiza `updated_at = now_utc`.
- Retorna `204 No Content`.

### 4.9. `POST /v1/sync/reviews`
- Body `SyncReviewsRequestDto`:
  - `reviews: Vec<ReviewLogDto>`:
    - `id: String` (UUID v4 gerado pelo cliente)
    - `card_id: String`
    - `deck_id: String`
    - `category_path: Vec<String>`
    - `reviewed_at: String` (ISO-8601)
    - `selected_letter: Option<String>` (**nullable!** `null` em cards abertos ou skipped; `"A".."F"` em MCQs)
    - `is_correct: bool`
    - `was_skipped: bool`
    - `fsrs_rating: i32` (`1` = Again, `3` = Good)
    - `response_time_ms: Option<i64>`
  - `card_states: Vec<CardStateDto>`:
    - `card_id: String`, `due: String`, `stability: f64`, `difficulty: f64`, `elapsed_days: f64`, `scheduled_days: f64`, `learning_steps: i32`, `reps: i32`, `lapses: i32`, `state: i32`, `last_review: Option<String>`, `updated_at: String`
- Semântica:
  - `reviews`: **append-only idempotente** (`INSERT OR IGNORE INTO review_logs ...` por `id`), gravando `received_at = now_utc` no servidor. Contabilizar `reviews_inserted` e `reviews_duplicate`.
  - `card_states`: **LWW por `updated_at`** (`incoming.updated_at >= existing.updated_at`). Contabilizar `card_states_upserted`.
- Retorna `200 OK` com `ApiEnvelope<SyncReviewsResponseDto>`:
  ```json
  {
    "success": true,
    "data": {
      "reviews_inserted": 1,
      "reviews_duplicate": 0,
      "card_states_upserted": 1,
      "server_time": "2026-12-20T16:00:00Z"
    }
  }
  ```

### 4.10. `GET /v1/sync/state?since=<ISO8601>`
- Query param opcional `since`.
- Quando `since` estiver presente:
  - `reviews`: `received_at > since` (usar `received_at` do servidor evita perder reviews offline feitos antes do último sync!).
  - `card_states`: `updated_at > since`.
- Quando `since` for omitido ou vazio: retorna todos os `reviews` e `card_states` (hidratação inicial após reinstalação).
- `groups`: retorna **todos** os grupos (inclusive tombstones `deleted = true`) para propagação LWW de exclusões.
- `settings`: retorna `UserSettingsDto` ou `null` caso ainda não exista.
- Retorna `200 OK` com `ApiEnvelope<SyncStateResponseDto>`:
  - `server_time`, `reviews`, `card_states`, `groups`, `settings`.

### 4.11. `PUT /v1/sync/settings`
- Body `UserSettingsDto`:
  - `daily_goal_cards: i32`
  - `daily_new_cards_limit: i32`
  - `speech_rate: f64`
  - `voice_identifier: Option<String>`
  - `updated_at: String`
- Semântica **LWW por `updated_at`**. Retorna `200 OK` com `ApiEnvelope<UserSettingsDto>` vencedor.

### 4.12. `GET /v1/stats/summary`
- Retorna `ApiEnvelope<StatsSummaryDto>` com `total_decks`, `total_cards`, `total_reviews`, `correct_reviews`, `accuracy_percent`.

---

## 5. Schema SQLite Recomendado

Ativar no startup:
```sql
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
```

```sql
CREATE TABLE IF NOT EXISTS decks (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    language TEXT NOT NULL DEFAULT 'en-US',
    version INTEGER NOT NULL DEFAULT 1,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS cards (
    id TEXT PRIMARY KEY,
    deck_id TEXT NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    card_type TEXT NOT NULL DEFAULT 'mcq',
    category_path_json TEXT NOT NULL,
    question TEXT NOT NULL,
    question_image TEXT NULL,
    question_images_json TEXT NOT NULL DEFAULT '[]',
    choices_json TEXT NOT NULL DEFAULT '[]',
    correct_letter TEXT NULL,
    answer TEXT NULL,
    answer_image TEXT NULL,
    answer_images_json TEXT NOT NULL DEFAULT '[]',
    answer_table_json TEXT NULL,
    explanation TEXT NULL,
    tags_json TEXT NOT NULL DEFAULT '[]'
);
CREATE INDEX IF NOT EXISTS idx_cards_deck_pos ON cards(deck_id, position);

-- Sem FK para cards(id), para preservar histórico FSRS durante re-imports/PUT de decks.
CREATE TABLE IF NOT EXISTS card_states (
    card_id TEXT PRIMARY KEY,
    due TEXT NOT NULL,
    stability REAL NOT NULL,
    difficulty REAL NOT NULL,
    elapsed_days REAL NOT NULL,
    scheduled_days REAL NOT NULL,
    learning_steps INTEGER NOT NULL,
    reps INTEGER NOT NULL,
    lapses INTEGER NOT NULL,
    state INTEGER NOT NULL,
    last_review TEXT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_card_states_updated ON card_states(updated_at);

CREATE TABLE IF NOT EXISTS review_logs (
    id TEXT PRIMARY KEY,
    card_id TEXT NOT NULL,
    deck_id TEXT NOT NULL,
    category_path_json TEXT NOT NULL,
    reviewed_at TEXT NOT NULL,
    selected_letter TEXT NULL,
    is_correct INTEGER NOT NULL,
    was_skipped INTEGER NOT NULL,
    fsrs_rating INTEGER NOT NULL,
    response_time_ms INTEGER NULL,
    received_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_review_logs_received ON review_logs(received_at);
CREATE INDEX IF NOT EXISTS idx_review_logs_card ON review_logs(card_id);

CREATE TABLE IF NOT EXISTS category_groups (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category_prefixes_json TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS user_settings (
    key TEXT PRIMARY KEY,
    daily_goal_cards INTEGER NOT NULL,
    daily_new_cards_limit INTEGER NOT NULL,
    speech_rate REAL NOT NULL,
    voice_identifier TEXT NULL,
    updated_at TEXT NOT NULL
);
```

### Notas de Migração (caso já exista banco antigo criado)
Se o banco já existir em produção com a versão anterior:
- Adicionar colunas em `cards`:
  - `ALTER TABLE cards ADD COLUMN card_type TEXT NOT NULL DEFAULT 'mcq';`
  - `ALTER TABLE cards ADD COLUMN question_image TEXT NULL;`
  - `ALTER TABLE cards ADD COLUMN question_images_json TEXT NOT NULL DEFAULT '[]';`
  - `ALTER TABLE cards ADD COLUMN answer TEXT NULL;`
  - `ALTER TABLE cards ADD COLUMN answer_image TEXT NULL;`
  - `ALTER TABLE cards ADD COLUMN answer_images_json TEXT NOT NULL DEFAULT '[]';`
  - `ALTER TABLE cards ADD COLUMN answer_table_json TEXT NULL;`
- Se `cards.correct_letter` tiver constraint `NOT NULL` em banco antigo, recriar a tabela `cards` com `correct_letter TEXT NULL` em uma migration transacional.
- Comparações de timestamp LWW e `?since=` devem comparar datas parseadas (`chrono::DateTime::parse_from_rfc3339`) em vez de string pura caso haja variação de precisão de segundos/milissegundos, e formatar `server_time` sempre em UTC ISO-8601 (`YYYY-MM-DDTHH:MM:SSZ` ou `.sssZ`).
