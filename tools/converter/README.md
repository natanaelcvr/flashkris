# Deck Converter & Uploader Tools

This directory holds Mac-side scripts that convert raw study material (e.g., Mehlman Medical PDFs/files once inspected) into Flashkris's standard `deck.json` format (see `docs/schemas/deck.schema.json`), validate it, and upload it to the TVBox homelab sync server.

## Included Right Now

- `sample_deck.json` — 5 original sample medical flashcards spanning two categories (`Internal Medicine › Cardiology` and `Internal Medicine › Renal`) so you can test the iOS voice loop, reports, and TVBox sync immediately.
- `validate_deck.py` — Pure Python 3 (stdlib only) validator and TVBox uploader.

## Usage

Validate a deck locally:
```bash
python3 tools/converter/validate_deck.py tools/converter/sample_deck.json
```

Validate and upload directly to the TVBox over Tailscale:
```bash
export FLASHKRIS_API_TOKEN="your-token"
python3 tools/converter/validate_deck.py tools/converter/sample_deck.json \
  --upload http://<TAILSCALE_IP>:8080
```

## Pending: Mehlman Medical Parser

Once you inspect the Mehlman Medical files, add a parser script here (e.g., `parse_mehlman.py`) that emits valid `deck.json` files into a gitignored `data/` folder:
- Keep `card.id` deterministic (e.g., hash of deck + question stem or question number) so re-importing updated decks preserves your FSRS review history.
- Never commit copyrighted source files or converted personal decks to Git (`data/`, `decks/`, `*.pdf`, `*.apkg` are gitignored).
