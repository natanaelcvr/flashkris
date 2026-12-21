# Prompt para o Agente do Backend (`homelab/services/flashkris-sync`)

Copie e envie o texto abaixo ao agente que vai implementar/atualizar o serviço Rust na TVBox:

---

Preciso implementar/atualizar o serviço `services/flashkris-sync` (Rust + Axum 0.8 + SQLite) para a TVBox ARM64 sobre Tailscale, alinhado 100% com o app iOS **Flashkris** (`docs/tvbox-backend/BACKEND_SPEC.md` e `docs/API_CONTRACT.md` do repo `flashkris`).

### Requisitos obrigatórios

1. **Contrato HTTP & Envelope (`ApiEnvelope<T>`):**
   - `GET /healthz` (sem auth) → `200 {"status":"ok"}`.
   - Todas as rotas `/v1/*` exigem `Authorization: Bearer <FLASHKRIS_API_TOKEN>` (401 com `{"success":false,"data":null,"error":"..."}` se inválido).
   - Endpoints:
     - `GET /v1/decks`
     - `GET /v1/decks/{id}`
     - `PUT /v1/decks/{id}`
     - `DELETE /v1/decks/{id}`
     - `GET /v1/groups` (`?include_deleted=false`)
     - `PUT /v1/groups/{id}`
     - `DELETE /v1/groups/{id}` (soft-delete tombstone `deleted = true`)
     - `POST /v1/sync/reviews`
     - `GET /v1/sync/state` (`?since=<ISO8601>`)
     - `PUT /v1/sync/settings`
     - `GET /v1/stats/summary`

2. **Suporte atualizado de Deck/Card (cards abertos + MCQ `A–F` + imagens base64):**
   - Aumentar o limite de corpo JSON no Axum (`DefaultBodyLimit::max(64 * 1024 * 1024)`) porque cards com `question_image` em base64 passam facilmente de 2 MiB.
   - Suportar `card_type`: `"open"` ou `"mcq"` (inferindo `"open"` se `choices` vier vazio/ausente).
   - **Cards `"open"`:** `choices: []`, `correct_letter: null`, `answer` obrigatório e não-vazio (short back), `answer_table` opcional (`{ headers: [String], rows: [[String]] }`), `explanation` opcional.
   - **Cards `"mcq"`:** `choices` com **2 a 6** itens aceitando letras **`A` até `F`** (incluindo `F`), e `correct_letter` obrigatório em `A–F`.
   - **Imagens:** persistir e devolver `question_image: Option<String>`, `question_images: Vec<String>`, `answer_image: Option<String>` e `answer_images: Vec<String>` (`#[serde(default)]`, base64 ou `data:image/...;base64,...`) para suportar carrossel na pergunta e na resposta/explicação quando houver múltiplas imagens. Recomenda-se também suportar/invocar o pipeline de compressão de imagens descrito em `tools/converter/compress_images.py` (ver `docs/tvbox-backend/BACKEND_SPEC.md` §2.2).
   - Em `PUT /v1/decks/{id}`, substituir apenas os registros de `cards` do deck atomicamente, **preservando `card_states` e `review_logs`** existentes pelo `card_id`.
   - Em `review_logs`, `selected_letter` é **nullable** (`Option<String>`), pois cards abertos e skips gravam `null`.

3. **Semântica Offline-First:**
   - `POST /v1/sync/reviews`: `review_logs` append-only idempotente por `id` (gravando `received_at` UTC no servidor); `card_states` LWW por `updated_at`.
   - `GET /v1/sync/state?since=`: filtrar `reviews` por `received_at > since`, `card_states` por `updated_at > since`, retornar todos os `groups` (inclusive tombstones `deleted = true`) e `settings`. Comparar timestamps parseando RFC 3339 (`chrono`).
   - `PUT /v1/groups/{id}` e `PUT /v1/sync/settings`: LWW por `updated_at`.

4. **Testes & Deploy:**
   - Escrever testes de integração (`cargo test`) cobrindo:
     - Auth 401 vs 200;
     - `PUT /v1/decks/{id}` e `GET /v1/decks/{id}` com mix de cards `"open"` (com `question_image` > 2 MiB) e `"mcq"` até `"F"`, preservando `card_states` após re-upload do deck;
     - Idempotência de `POST /v1/sync/reviews` com `selected_letter: null` e `"F"`;
     - LWW em `card_states`, `groups` (incluindo tombstone `DELETE`) e `settings`;
     - `GET /v1/sync/state` com e sem `since`.
   - Garantir `Dockerfile` multi-arch / ARM64 compatível com a TVBox (`RK3318`) e volume persistente para o SQLite (WAL mode).

### Validação final com o repo `flashkris`

Depois que o servidor subir (localmente ou na TVBox), rodar a partir do repo `flashkris`:
```bash
export FLASHKRIS_API_TOKEN="<token>"
python3 tools/converter/validate_deck.py data/mehlman-gen-path-test20.json \
  --upload http://<HOST>:8080
curl -H "Authorization: Bearer $FLASHKRIS_API_TOKEN" http://<HOST>:8080/v1/decks/mehlman-gen-path-test20 | head -c 500
```
