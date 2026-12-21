#!/usr/bin/env python3
"""Extract raw notes, HTML tables, and zstd-decompressed Front images from an Anki .apkg archive for AI conversion."""

import argparse
import base64
import html
import json
import mimetypes
import re
import sqlite3
import subprocess
import tempfile
import zipfile
from html.parser import HTMLParser
from pathlib import Path
from typing import Optional

from compress_images import compress_image_bytes


class _TableParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.tables: list[list[list[str]]] = []
        self._in_table = False
        self._in_row = False
        self._in_cell = False
        self._cur_table: list[list[str]] = []
        self._cur_row: list[str] = []
        self._cur_cell: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, Optional[str]]]) -> None:
        t = tag.lower()
        if t == "table":
            self._in_table = True
            self._cur_table = []
        elif t == "tr" and self._in_table:
            self._in_row = True
            self._cur_row = []
        elif t in ("td", "th") and self._in_row:
            self._in_cell = True
            self._cur_cell = []
        elif t == "br" and self._in_cell:
            self._cur_cell.append(" ")

    def handle_endtag(self, tag: str) -> None:
        t = tag.lower()
        if t in ("td", "th") and self._in_cell:
            text = re.sub(r"\s+", " ", html.unescape("".join(self._cur_cell)).replace("\u00a0", " ").replace("\u00ad", "")).strip()
            self._cur_row.append(text)
            self._in_cell = False
        elif t == "tr" and self._in_row:
            if any(cell for cell in self._cur_row):
                self._cur_table.append(self._cur_row)
            self._in_row = False
        elif t == "table" and self._in_table:
            if self._cur_table:
                self.tables.append(self._cur_table)
            self._in_table = False

    def handle_data(self, data: str) -> None:
        if self._in_cell:
            self._cur_cell.append(data)


def extract_multi_column_table(raw_html: str) -> Optional[dict]:
    """Return `{"headers": [...], "rows": [[...]]}` for the first multi-column HTML table, if any."""
    if "<table" not in raw_html.lower():
        return None
    parser = _TableParser()
    parser.feed(raw_html)
    for tbl in parser.tables:
        max_cols = max((len(r) for r in tbl), default=0)
        if max_cols >= 2 and len(tbl) >= 2:
            return {
                "headers": tbl[0],
                "rows": tbl[1:],
            }
    return None


def clean_html_preserving_text(raw_html: str) -> str:
    """Strip Anki/Word HTML tags while keeping clean original display text and line structure."""
    text = re.sub(r"<img[^>]*>", "", raw_html, flags=re.IGNORECASE)
    # Collapse source-wrapped newlines from MS Word / Anki HTML before turning block tags into line breaks.
    text = re.sub(r"[\r\n]+", " ", text)
    text = re.sub(r"<br\s*/?>", "\n", text, flags=re.IGNORECASE)
    text = re.sub(r"</?(?:div|p|li|tr)[^>]*>", "\n", text, flags=re.IGNORECASE)
    text = re.sub(r"</(?:td|th)>", " ", text, flags=re.IGNORECASE)
    text = re.sub(r"<[^>]+>", "", text)
    text = html.unescape(text).replace("\u00a0", " ").replace("\u00ad", "")
    # Repair MS Word Wingdings/Symbol arrow corruption (" à " -> " --> ").
    text = re.sub(r"\s+à\s+", " --> ", text)
    lines = [re.sub(r"[ \t]+", " ", ln).strip() for ln in text.splitlines()]
    return "\n".join(ln for ln in lines if ln)


def decompress_zstd_bytes(data: bytes) -> bytes:
    if data[:4] == b"\x28\xb5\x2f\xfd":
        proc = subprocess.run(
            ["zstd", "-d", "-c"],
            input=data,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
        )
        return proc.stdout
    return data


def parse_media_map(raw_media_bytes: bytes, zf: zipfile.ZipFile) -> dict[str, bytes]:
    """Resolve Anki media filenames (both legacy JSON and modern protobuf media manifest) to image bytes."""
    decompressed = decompress_zstd_bytes(raw_media_bytes)
    stripped = decompressed.lstrip()
    media_by_name: dict[str, bytes] = {}

    if stripped.startswith(b"{"):
        mapping = json.loads(decompressed.decode("utf-8"))
        for idx_key, filename in mapping.items():
            if idx_key in zf.namelist():
                media_by_name[filename] = decompress_zstd_bytes(zf.read(idx_key))
        return media_by_name

    # Modern Anki protobuf MediaEntries: repeated MediaEntry { string name = 1; uint32 size = 2; bytes sha1 = 3; }
    pos = 0
    idx = 0
    while pos < len(decompressed):
        tag = decompressed[pos]
        pos += 1
        if tag != 0x0A:
            break
        length = 0
        shift = 0
        while pos < len(decompressed):
            b = decompressed[pos]
            pos += 1
            length |= (b & 0x7F) << shift
            if not (b & 0x80):
                break
            shift += 7
        entry = decompressed[pos : pos + length]
        pos += length
        if entry and entry[0] == 0x0A:
            epos = 1
            nlen = 0
            nshift = 0
            while epos < len(entry):
                b = entry[epos]
                epos += 1
                nlen |= (b & 0x7F) << nshift
                if not (b & 0x80):
                    break
                nshift += 7
            filename = entry[epos : epos + nlen].decode("utf-8", errors="replace")
            zip_key = str(idx)
            if zip_key in zf.namelist():
                media_by_name[filename] = decompress_zstd_bytes(zf.read(zip_key))
        idx += 1

    return media_by_name


def _extract_field_images(
    raw_html: str,
    media_map: dict[str, bytes],
    compress_images: bool,
    max_dim: int,
    quality: int,
) -> list[str]:
    img_matches = re.findall(r'<img[^>]+src=["\']([^"\']+)["\']', raw_html, flags=re.IGNORECASE)
    encoded: list[str] = []
    for raw_src in img_matches:
        img_name = html.unescape(raw_src)
        if img_name in media_map:
            img_bytes = media_map[img_name]
            if compress_images:
                img_bytes, mime = compress_image_bytes(img_bytes, max_dim=max_dim, quality=quality)
            else:
                mime, _ = mimetypes.guess_type(img_name)
                mime = mime or "image/png"
            b64 = base64.b64encode(img_bytes).decode("ascii")
            encoded.append(f"data:{mime};base64,{b64}")
    return encoded


def extract_apkg_notes(
    apkg_path: Path,
    compress_images: bool = False,
    max_dim: int = 1280,
    quality: int = 85,
) -> list[dict]:
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        with zipfile.ZipFile(apkg_path, "r") as zf:
            names = set(zf.namelist())
            media_bytes = zf.read("media") if "media" in names else b"{}"
            media_map = parse_media_map(media_bytes, zf)

            if "collection.anki21b" in names:
                db_bytes = decompress_zstd_bytes(zf.read("collection.anki21b"))
            elif "collection.anki21" in names:
                db_bytes = zf.read("collection.anki21")
            else:
                db_bytes = zf.read("collection.anki2")

            db_path = tmp / "collection.sqlite"
            db_path.write_bytes(db_bytes)

        conn = sqlite3.connect(db_path)
        conn.create_collation("unicase", lambda a, b: (a.lower() > b.lower()) - (a.lower() < b.lower()))
        rows = conn.execute("SELECT id, guid, tags, flds FROM notes ORDER BY id").fetchall()
        conn.close()

    extracted = []
    for nid, guid, tags, flds in rows:
        parts = flds.split("\x1f")
        front_raw = parts[0] if len(parts) > 0 else ""
        back_raw = parts[1] if len(parts) > 1 else ""
        extra_raw = parts[2] if len(parts) > 2 else ""

        question_images = _extract_field_images(front_raw, media_map, compress_images, max_dim, quality)
        answer_images = _extract_field_images(back_raw, media_map, compress_images, max_dim, quality)

        back_table = extract_multi_column_table(back_raw)
        back_for_text = re.sub(r"<table\b.*?</table>", "", back_raw, flags=re.IGNORECASE | re.DOTALL) if back_table else back_raw

        extracted.append({
            "note_id": nid,
            "guid": guid,
            "tags": [t for t in tags.strip().split() if t],
            "front_text": clean_html_preserving_text(front_raw),
            "back_text": clean_html_preserving_text(back_for_text),
            "back_table": back_table,
            "extra_text": clean_html_preserving_text(extra_raw),
            "question_image": question_images[0] if question_images else None,
            "question_images": question_images,
            "answer_image": answer_images[0] if answer_images else None,
            "answer_images": answer_images,
        })

    return extracted


def main() -> None:
    parser = argparse.ArgumentParser(description="Extract notes + embedded Front images from an Anki .apkg into JSON.")
    parser.add_argument("apkg_file", type=Path, help="Path to .apkg file")
    parser.add_argument("-o", "--output", type=Path, required=True, help="Output intermediate JSON path (keep inside data/)")
    parser.add_argument("--limit", type=int, default=0, help="Optional max notes to export")
    parser.add_argument("--compress-images", action="store_true", help="Loss-minimized image compression via compress_images.py")
    parser.add_argument("--max-dim", type=int, default=1280, help="Max image edge when compressing (default: 1280)")
    parser.add_argument("--quality", type=int, default=85, help="JPEG quality when compressing (default: 85)")
    args = parser.parse_args()

    notes = extract_apkg_notes(
        args.apkg_file,
        compress_images=args.compress_images,
        max_dim=args.max_dim,
        quality=args.quality,
    )
    if args.limit > 0:
        notes = notes[: args.limit]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(notes, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Extracted {len(notes)} notes to {args.output}")


if __name__ == "__main__":
    main()
