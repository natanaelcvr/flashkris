# Deck Converter & Uploader Tools

This directory holds Mac-side scripts that extract Anki `.apkg` decks into intermediate JSON for AI-assisted conversion into Flashkris's `deck.json` format (see `docs/schemas/deck.schema.json`), validate `deck.json`, and upload it to the TVBox homelab sync server.

## Included Tools

- `extract_apkg.py` — Extracts notes from modern Anki `.apkg` files (including `zstd`-compressed `collection.anki21b` and embedded Front images as base64 `data:image/...;base64,...` URIs, supporting multiple images per card) while preserving clean original display text.
- `compress_images.py` — Loss-minimized image compressor (`Pillow` → `sips` → `ffmpeg`) that caps longest edge at 1280px and converts opaque screenshots/PNGs to JPEG quality 85 only when smaller; works on single files, as a Python module, or directly on `deck.json`.
- `validate_deck.py` — Pure Python 3 (stdlib only) validator (supports both `open` cards and `mcq` cards up to `A–F`, `question_image`, `question_images`, `answer_image`, and `answer_images`) and TVBox uploader (`PUT /v1/decks/{id}`).

## Conversion Rules (for AI Conversion -> TVBox Upload)

1. **Card types:**
   - **Open flashcards (`"card_type": "open"`):** Leave `"choices": []` and `"correct_letter": null`. Put the concise short back in `"answer"` (read aloud on `"reveal"` / `"answer"`) and the detailed reasoning in `"explanation"` (read aloud on `"explain"`).
   - **Multiple choice (`"card_type": "mcq"`):** Provide 2 to 6 choices (`"A"`–`"F"`) and `"correct_letter"`.
2. **Display text vs. TTS:** Keep `"question"`, `"answer"`, `"choices"`, and `"explanation"` in clean original display text (HTML/Word tags stripped, preserving natural line breaks). Flashkris normalizes TTS-only artifacts (`-->`, `HY`, `t(9;22)`, `bp 150/90`, etc.) at speech runtime via `SpeechTextNormalizer` without altering what is displayed.
3. **Images:** Put Front images in `"question_image"` (single image) and/or `"question_images"` (array of `data:image/png;base64,...` / `data:image/jpeg;base64,...` when a card has multiple images), and auxiliary Back/explanation images in `"answer_image"` and/or `"answer_images"` (shown in Standard mode after reveal). When `Back` contains only an image with no text, set `"answer": "Analyze the images."` and keep `"explanation"` only if text exists. Compress large screenshots with `compress_images.py` before upload.
4. **Stable IDs & Categories:** Use deterministic IDs (e.g., `mehlman-genpath-<guid>`) so re-imports preserve FSRS history, and assign hierarchical `"category_path"` arrays (e.g., `["Pathology", "General Pathology", "Neoplasia"]`).
5. **Git safety:** Never commit converted personal decks or source `.apkg`/`.pdf` files (`data/`, `decks/`, `*.apkg`, `*.pdf` are gitignored).

## Usage

Extract an `.apkg` into `data/` (gitignored), with optional `--compress-images`:
```bash
python3 tools/converter/extract_apkg.py "/Volumes/hd/_Mehlmanmedical Dermatology.apkg" \
  -o data/mehlman-dermatology-raw.json --compress-images
```

Compress images inside an existing `deck.json` in place:
```bash
python3 tools/converter/compress_images.py data/mehlman-dermatology.json --in-place
```

Validate a converted `deck.json`:
```bash
python3 tools/converter/validate_deck.py data/mehlman-gen-path-test20.json
```

Validate and upload directly to the TVBox over Tailscale:
```bash
export FLASHKRIS_API_TOKEN="your-token"
python3 tools/converter/validate_deck.py data/mehlman-gen-path-test20.json \
  --upload http://<TAILSCALE_IP>:8080
```
