#!/usr/bin/env python3
"""Loss-minimized image compressor for Flashkris flashcards (files, data URIs, and deck.json).

Designed for both Mac-side deck conversion and TVBox/Linux backend ingestion:
1. Uses Pillow (in-memory) if available, falling back to macOS `sips` or cross-platform `ffmpeg`.
2. Caps the longest edge at `--max-dim` (default 1280px) without upscaling.
3. Converts opaque PNG screenshots/diagrams to high-quality JPEG (default quality 85) and keeps
   the compressed result only when it is strictly smaller than the original bytes.
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import Tuple

try:
    from PIL import Image, ImageOps  # type: ignore
    HAS_PILLOW = True
except ImportError:
    HAS_PILLOW = False


def detect_mime(data: bytes) -> str:
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return "image/webp"
    if data.startswith(b"GIF8"):
        return "image/gif"
    return "application/octet-stream"


def _compress_with_pillow(data: bytes, max_dim: int, quality: int) -> Tuple[bytes, str]:
    with Image.open(io.BytesIO(data)) as img:
        img = ImageOps.exif_transpose(img)
        w, h = img.size
        if max(w, h) > max_dim:
            scale = max_dim / float(max(w, h))
            new_size = (max(1, int(round(w * scale))), max(1, int(round(h * scale))))
            img = img.resize(new_size, Image.Resampling.LANCZOS)

        has_transparency = False
        if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
            rgba = img.convert("RGBA")
            extrema = rgba.getchannel("A").getextrema()
            has_transparency = extrema[0] < 250
            if has_transparency:
                out_buf = io.BytesIO()
                rgba.save(out_buf, format="PNG", optimize=True)
                cand = out_buf.getvalue()
                if len(cand) < len(data):
                    return cand, "image/png"
                return data, detect_mime(data)
            img = rgba.convert("RGB")
        elif img.mode != "RGB":
            img = img.convert("RGB")

        out_buf = io.BytesIO()
        img.save(out_buf, format="JPEG", quality=quality, optimize=True, progressive=True)
        cand = out_buf.getvalue()
        if len(cand) < len(data):
            return cand, "image/jpeg"
        return data, detect_mime(data)


def _compress_with_sips(data: bytes, max_dim: int, quality: int) -> Tuple[bytes, str]:
    orig_mime = detect_mime(data)
    ext = ".png" if orig_mime == "image/png" else ".jpg"
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        src = tmp / f"in{ext}"
        dst = tmp / "out.jpg"
        src.write_bytes(data)

        # Query pixel dimensions via sips
        info = subprocess.run(
            ["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(src)],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=False,
        ).stdout
        dims = {}
        for line in info.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                try:
                    dims[k.strip()] = int(v.strip())
                except ValueError:
                    pass
        w = dims.get("pixelWidth", 0)
        h = dims.get("pixelHeight", 0)

        cmd = ["sips", "-s", "format", "jpeg", "-s", "formatOptions", str(quality)]
        if max(w, h) > max_dim:
            cmd.extend(["-Z", str(max_dim)])
        cmd.extend([str(src), "--out", str(dst)])

        proc = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if proc.returncode == 0 and dst.exists():
            cand = dst.read_bytes()
            if len(cand) < len(data):
                return cand, "image/jpeg"
    return data, orig_mime


def _compress_with_ffmpeg(data: bytes, max_dim: int, quality: int) -> Tuple[bytes, str]:
    orig_mime = detect_mime(data)
    # Map JPEG quality 1..100 to ffmpeg q:v 2..31 (2 = highest quality, 31 = lowest)
    qv = max(2, min(12, round(2 + (100 - quality) * 0.25)))
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        src = tmp / "in.img"
        dst = tmp / "out.jpg"
        src.write_bytes(data)
        vf = f"scale='min({max_dim},iw)':'min({max_dim},ih)':force_original_aspect_ratio=decrease"
        cmd = [
            "ffmpeg", "-y", "-loglevel", "error",
            "-i", str(src),
            "-vf", vf,
            "-q:v", str(qv),
            str(dst),
        ]
        proc = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if proc.returncode == 0 and dst.exists():
            cand = dst.read_bytes()
            if len(cand) < len(data):
                return cand, "image/jpeg"
    return data, orig_mime


def compress_image_bytes(data: bytes, max_dim: int = 1280, quality: int = 85) -> Tuple[bytes, str]:
    """Compress raw image bytes with minimal visual loss, returning `(bytes, mime_type)`."""
    if not data:
        return data, "application/octet-stream"
    if HAS_PILLOW:
        return _compress_with_pillow(data, max_dim=max_dim, quality=quality)
    if shutil.which("sips"):
        return _compress_with_sips(data, max_dim=max_dim, quality=quality)
    if shutil.which("ffmpeg"):
        return _compress_with_ffmpeg(data, max_dim=max_dim, quality=quality)
    return data, detect_mime(data)


def compress_data_uri(value: str, max_dim: int = 1280, quality: int = 85) -> str:
    """Compress a `data:image/...;base64,...` URI or raw base64 string, returning a `data:...;base64,...` URI."""
    trimmed = value.strip()
    if "," in trimmed and "base64" in trimmed.split(",", 1)[0].lower():
        b64_part = trimmed.split(",", 1)[1]
    else:
        b64_part = trimmed
    raw = base64.b64decode(b64_part)
    compressed, mime = compress_image_bytes(raw, max_dim=max_dim, quality=quality)
    out_b64 = base64.b64encode(compressed).decode("ascii")
    return f"data:{mime};base64,{out_b64}"


def compress_deck_json(deck_path: Path, out_path: Path, max_dim: int = 1280, quality: int = 85) -> Tuple[int, int, int]:
    """Compress all question and answer image entries in a deck.json file."""
    data = json.loads(deck_path.read_text(encoding="utf-8"))
    before_bytes = 0
    after_bytes = 0
    count = 0

    for card in data.get("cards", []):
        for single_key, list_key in (("question_image", "question_images"), ("answer_image", "answer_images")):
            if isinstance(card.get(single_key), str) and card[single_key].strip():
                orig = card[single_key]
                before_bytes += len(orig)
                comp = compress_data_uri(orig, max_dim=max_dim, quality=quality)
                card[single_key] = comp
                after_bytes += len(comp)
                count += 1

            if isinstance(card.get(list_key), list) and card[list_key]:
                new_list = []
                for idx, item in enumerate(card[list_key]):
                    if isinstance(item, str) and item.strip():
                        before_bytes += len(item)
                        # Reuse already compressed first image if identical to single_key
                        if idx == 0 and isinstance(card.get(single_key), str):
                            comp = card[single_key]
                        else:
                            comp = compress_data_uri(item, max_dim=max_dim, quality=quality)
                        new_list.append(comp)
                        after_bytes += len(comp)
                        if idx > 0 or not card.get(single_key):
                            count += 1
                card[list_key] = new_list

    out_path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    return count, before_bytes, after_bytes


def main() -> None:
    parser = argparse.ArgumentParser(description="Compress Flashkris images or deck.json embedded images.")
    parser.add_argument("input", type=Path, help="Input image file or deck.json")
    parser.add_argument("-o", "--output", type=Path, help="Output file path (or use --in-place)")
    parser.add_argument("--in-place", action="store_true", help="Overwrite input file")
    parser.add_argument("--max-dim", type=int, default=1280, help="Max width/height in pixels (default: 1280)")
    parser.add_argument("--quality", type=int, default=85, help="JPEG quality 1-100 (default: 85)")
    args = parser.parse_args()

    out = args.input if args.in_place else args.output
    if out is None:
        raise SystemExit("Provide --output <path> or --in-place.")

    if args.input.suffix.lower() == ".json":
        count, before_b, after_b = compress_deck_json(args.input, out, max_dim=args.max_dim, quality=args.quality)
        pct = ((before_b - after_b) / before_b * 100.0) if before_b else 0.0
        print(f"Compressed {count} image(s) in {out}: {before_b:,} -> {after_b:,} base64 chars (-{pct:.1f}%).")
    else:
        raw = args.input.read_bytes()
        comp, mime = compress_image_bytes(raw, max_dim=args.max_dim, quality=args.quality)
        out.write_bytes(comp)
        pct = ((len(raw) - len(comp)) / len(raw) * 100.0) if raw else 0.0
        print(f"Compressed {args.input.name} ({mime}): {len(raw):,} -> {len(comp):,} bytes (-{pct:.1f}%).")


if __name__ == "__main__":
    main()
