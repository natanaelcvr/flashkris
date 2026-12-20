#!/usr/bin/env python3
"""Validate a Flashkris deck.json file and optionally upload it to flashkris-sync."""

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

VALID_LETTERS = {"A", "B", "C", "D", "E"}
ID_PATTERN = re.compile(r"^[a-zA-Z0-9._-]+$")


def validate_deck(data: dict) -> list[str]:
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["Root JSON value must be an object."]

    deck_id = data.get("id")
    if not isinstance(deck_id, str) or not ID_PATTERN.match(deck_id):
        errors.append("Deck 'id' must be a non-empty slug matching ^[a-zA-Z0-9._-]+$.")

    name = data.get("name")
    if not isinstance(name, str) or not name.strip():
        errors.append("Deck 'name' must be a non-empty string.")

    cards = data.get("cards")
    if not isinstance(cards, list) or not cards:
        errors.append("Deck 'cards' must be a non-empty array.")
        return errors

    seen_ids: set[str] = set()
    for idx, card in enumerate(cards):
        prefix = f"cards[{idx}]"
        if not isinstance(card, dict):
            errors.append(f"{prefix}: must be an object.")
            continue

        cid = card.get("id")
        if not isinstance(cid, str) or not cid.strip():
            errors.append(f"{prefix}: 'id' must be a non-empty string.")
        elif cid in seen_ids:
            errors.append(f"{prefix}: duplicate card id '{cid}'.")
        else:
            seen_ids.add(cid)

        cat = card.get("category_path")
        if not isinstance(cat, list) or not cat or not all(isinstance(x, str) and x.strip() for x in cat):
            errors.append(f"{prefix} ({cid}): 'category_path' must be a non-empty array of strings.")

        question = card.get("question")
        if not isinstance(question, str) or not question.strip():
            errors.append(f"{prefix} ({cid}): 'question' must be a non-empty string.")

        choices = card.get("choices")
        if not isinstance(choices, list) or not (2 <= len(choices) <= 5):
            errors.append(f"{prefix} ({cid}): 'choices' must have between 2 and 5 items.")
            continue

        choice_letters: set[str] = set()
        for c_idx, choice in enumerate(choices):
            if not isinstance(choice, dict):
                errors.append(f"{prefix}.choices[{c_idx}]: must be an object.")
                continue
            letter = str(choice.get("letter", "")).strip().upper()
            text = choice.get("text")
            if letter not in VALID_LETTERS:
                errors.append(f"{prefix}.choices[{c_idx}]: invalid letter '{letter}'.")
            elif letter in choice_letters:
                errors.append(f"{prefix}.choices[{c_idx}]: duplicate choice letter '{letter}'.")
            else:
                choice_letters.add(letter)
            if not isinstance(text, str) or not text.strip():
                errors.append(f"{prefix}.choices[{c_idx}]: 'text' must be a non-empty string.")

        correct = str(card.get("correct_letter", "")).strip().upper()
        if correct not in choice_letters:
            errors.append(f"{prefix} ({cid}): 'correct_letter' ('{correct}') not found in choices {sorted(choice_letters)}.")

    return errors


def upload_deck(base_url: str, token: str, deck_id: str, raw_bytes: bytes) -> None:
    url = f"{base_url.rstrip('/')}/v1/decks/{deck_id}"
    req = urllib.request.Request(
        url,
        data=raw_bytes,
        method="PUT",
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = resp.read().decode("utf-8", errors="replace")
            print(f"Upload succeeded ({resp.status}): {body}")
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(f"Upload failed (HTTP {exc.code}): {body}") from exc


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate and optionally upload a Flashkris deck.json.")
    parser.add_argument("deck_file", type=Path, help="Path to deck.json")
    parser.add_argument("--upload", metavar="BASE_URL", help="TVBox server base URL, e.g. http://100.x.y.z:8080")
    parser.add_argument("--token", help="Bearer token (defaults to FLASHKRIS_API_TOKEN env var)")
    args = parser.parse_args()

    raw_bytes = args.deck_file.read_bytes()
    data = json.loads(raw_bytes.decode("utf-8"))
    errors = validate_deck(data)
    if errors:
        print("Validation FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        raise SystemExit(1)

    print(f"Validation OK: deck '{data['id']}' ({len(data['cards'])} cards).")

    if args.upload:
        token = args.token or os.environ.get("FLASHKRIS_API_TOKEN")
        if not token:
            raise SystemExit("ERROR: Provide --token or set FLASHKRIS_API_TOKEN to upload.")
        upload_deck(args.upload, token, data["id"], raw_bytes)


if __name__ == "__main__":
    main()
