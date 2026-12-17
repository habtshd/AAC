#!/usr/bin/env python3
"""Generate male voice clips for every tile and sentence in the AAC vocabulary.

Writes `assets/audio/<lang>/<slug>_male.mp3` next to the existing female clips.
The app plays the `_male` clip when the user picks the male voice, and falls
back to the female clip when a male clip is missing.

Providers:
  am, en  -> Microsoft Azure Speech neural voices (REST API)
  om, ti  -> Addis AI API (endpoint and request format must be confirmed first)

Keys are read from environment variables only. Nothing is written to the repo.
  AZURE_SPEECH_KEY      Azure Speech resource key
  AZURE_SPEECH_REGION   Azure region, for example eastus
  ADDIS_AI_API_KEY      Addis AI key
  ADDIS_AI_URL          Addis AI TTS endpoint (set once confirmed)

Usage:
  python3 scripts/generate_male_voices.py              # dry run: plan + key check
  python3 scripts/generate_male_voices.py --run        # generate missing clips
  python3 scripts/generate_male_voices.py --run --lang am --limit 20

Only the Python standard library is used.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
VOCAB = ROOT / "assets" / "seed" / "vocabulary.json"
CONVERSATIONS = ROOT / "assets" / "seed" / "conversations.json"
AUDIO_ROOT = ROOT / "assets"

LANGS = ("am", "en", "om", "ti")

# Male Azure neural voices. Amharic is am-ET-AmehaNeural (male).
AZURE_VOICES = {
    "am": ("am-ET", "am-ET-AmehaNeural"),
    "en": ("en-US", "en-US-GuyNeural"),
}
AZURE_FORMAT = "audio-24khz-96kbitrate-mono-mp3"


def _from_entry(entry: dict) -> list[tuple[str, str, str]]:
    """(lang, text, female relative path) for one word, tile or response."""
    out = []
    by_lang = entry.get("audio_by_lang") or {}
    for lang in LANGS:
        text = (entry.get(lang) or "").strip()
        if not text:
            continue
        path = entry.get(f"audio_{lang}") or by_lang.get(lang)
        if not path and entry.get("slug"):
            path = f"audio/{lang}/{entry['slug']}.mp3"
        if path:
            out.append((lang, text, path))
    return out


def clip_sources() -> list[tuple[str, str, str]]:
    """Every word, tile, response and conversation line: (lang, text, female path)."""
    data = json.loads(VOCAB.read_text(encoding="utf-8"))
    out: list[tuple[str, str, str]] = []
    for cat in data.get("categories", []):
        for item in cat.get("items", []):
            out += _from_entry(item)
    for section in ("communicator_tiles", "response_items"):
        for entry in data.get(section, []):
            out += _from_entry(entry)
    conv = json.loads(CONVERSATIONS.read_text(encoding="utf-8"))
    for c in conv.get("conversations", []):
        for turn in c.get("turns", []):
            for lang in LANGS:
                text = (turn.get(f"text_{lang}") or "").strip()
                path = turn.get(f"audio_{lang}")
                if text and path:
                    out.append((lang, text, path))
    return out


def male_path(female: str) -> str | None:
    """`audio/<lang>/<name>.mp3` -> `audio/<lang>/<name>_male.mp3`."""
    if not female.startswith("audio/"):
        return None
    stem, dot, ext = female.rpartition(".")
    return f"{stem}_male.{ext}" if dot else None


def plan(langs: set[str], only_missing: bool) -> list[tuple[str, str, str]]:
    """(lang, text, male relative path) for each clip still to generate."""
    jobs = []
    seen = set()
    for lang, text, female in clip_sources():
        if lang not in langs:
            continue
        rel = male_path(female)
        if not rel or rel in seen:
            continue
        seen.add(rel)
        out = AUDIO_ROOT / rel
        if only_missing and out.exists() and out.stat().st_size > 0:
            continue
        jobs.append((lang, text, rel))
    return jobs


def azure_tts(text: str, lang: str, key: str, region: str) -> bytes:
    locale, voice = AZURE_VOICES[lang]
    ssml = (
        f"<speak version='1.0' xml:lang='{locale}'>"
        f"<voice name='{voice}'>{escape(text)}</voice></speak>"
    )
    req = urllib.request.Request(
        f"https://{region}.tts.speech.microsoft.com/cognitiveservices/v1",
        data=ssml.encode("utf-8"),
        method="POST",
        headers={
            "Ocp-Apim-Subscription-Key": key,
            "Content-Type": "application/ssml+xml",
            "X-Microsoft-OutputFormat": AZURE_FORMAT,
            "User-Agent": "aac-voice-generator",
        },
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read()


def addis_tts(text: str, lang: str, key: str, url: str) -> bytes:
    # The Addis AI request and response format is not confirmed yet, so this
    # refuses to guess. Fill this in from the Addis AI docs before using --run
    # for om or ti.
    raise NotImplementedError(
        "Addis AI request format is not confirmed; see scripts/generate_male_voices.py"
    )


def key_status() -> dict[str, bool]:
    return {
        "AZURE_SPEECH_KEY": bool(os.environ.get("AZURE_SPEECH_KEY")),
        "AZURE_SPEECH_REGION": bool(os.environ.get("AZURE_SPEECH_REGION")),
        "ADDIS_AI_API_KEY": bool(os.environ.get("ADDIS_AI_API_KEY")),
        "ADDIS_AI_URL": bool(os.environ.get("ADDIS_AI_URL")),
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--run", action="store_true", help="generate files (default is a dry run)")
    ap.add_argument("--lang", action="append", choices=LANGS, help="limit to a language (repeatable)")
    ap.add_argument("--limit", type=int, default=0, help="stop after N clips")
    ap.add_argument("--all", action="store_true", help="regenerate clips that already exist")
    args = ap.parse_args()

    langs = set(args.lang or LANGS)
    jobs = plan(langs, only_missing=not args.all)
    if args.limit:
        jobs = jobs[: args.limit]

    keys = key_status()
    print("Keys present:", ", ".join(f"{k}={'yes' if v else 'no'}" for k, v in keys.items()))
    per_lang: dict[str, int] = {}
    for lang, _, _ in jobs:
        per_lang[lang] = per_lang.get(lang, 0) + 1
    print("Clips to generate:", per_lang or "none", f"(total {len(jobs)})")

    if not args.run:
        print("Dry run. Pass --run to generate.")
        return 0

    failures: list[str] = []
    for n, (lang, text, rel) in enumerate(jobs, 1):
        out = AUDIO_ROOT / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        try:
            if lang in AZURE_VOICES:
                key = os.environ.get("AZURE_SPEECH_KEY")
                region = os.environ.get("AZURE_SPEECH_REGION")
                if not key or not region:
                    print("Missing AZURE_SPEECH_KEY or AZURE_SPEECH_REGION", file=sys.stderr)
                    return 2
                audio = azure_tts(text, lang, key, region)
            else:
                key = os.environ.get("ADDIS_AI_API_KEY")
                url = os.environ.get("ADDIS_AI_URL")
                if not key or not url:
                    print("Missing ADDIS_AI_API_KEY or ADDIS_AI_URL", file=sys.stderr)
                    return 2
                audio = addis_tts(text, lang, key, url)
            if not audio:
                raise ValueError("empty audio returned")
            tmp = out.with_suffix(".tmp")
            tmp.write_bytes(audio)
            tmp.replace(out)
            print(f"[{n}/{len(jobs)}] ok  {rel}")
        except (urllib.error.URLError, ValueError, NotImplementedError) as exc:
            failures.append(f"{rel}: {exc}")
            print(f"[{n}/{len(jobs)}] FAIL {rel}: {exc}", file=sys.stderr)
    if failures:
        print(f"{len(failures)} failed", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
