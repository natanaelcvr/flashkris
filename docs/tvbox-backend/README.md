# Flashkris TVBox Backend (`flashkris-sync`) — Handoff Docs

Esta pasta reúne todas as instruções, contratos de API, schema SQLite, regras de negócio e testes de fumaça para repassar ao agente responsável por implementar ou atualizar o backend Rust (`axum` + SQLite) no repositório `homelab` (`services/flashkris-sync`).

## Arquivos nesta pasta

- [BACKEND_SPEC.md](./BACKEND_SPEC.md) — Especificação técnica completa: arquitetura, autenticação, envelope JSON, payload de decks (`open`, `mcq A–F`, `question_image`), schema SQLite, semântica LWW/idempotência e armadilhas críticas (como `DefaultBodyLimit` do Axum para imagens base64).
- [AGENT_HANDOFF_PROMPT.md](./AGENT_HANDOFF_PROMPT.md) — Prompt pronto para copiar e enviar diretamente ao agente no repositório `homelab`, com checklist de aceite e comandos `curl` de verificação.

## Documentos de referência no repositório `flashkris`

- [API_CONTRACT.md](../API_CONTRACT.md) — Contrato HTTP v1 compartilhado entre cliente Swift, `validate_deck.py` e servidor Rust.
- [deck.schema.json](../schemas/deck.schema.json) — JSON Schema autoritativo de `deck.json`.
- [SyncClient.swift](../../Packages/FlashkrisCore/Sources/FlashkrisCore/Sync/SyncClient.swift) — Cliente Swift que consome exatamente essas rotas.
- [DeckDTO.swift](../../Packages/FlashkrisCore/Sources/FlashkrisCore/Models/DeckDTO.swift) — DTOs autoritativos em Swift (`Codable`).
