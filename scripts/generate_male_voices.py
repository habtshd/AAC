#!/usr/bin/env python3
"""Generate male voice clips for every tile and sentence in the AAC vocabulary.

Writes `assets/audio/<lang>/<slug>_male.mp3` next to the existing female clips.
The app plays the `_male` clip when the user picks the male voice, and falls
back to the female clip when a male clip is missing.

Providers:
  am, om, ti -> Addis AI, the same voices the server uses (worker/tts.js):
                am-nahom, om-bikila, ti-berhane
  en         -> Microsoft Azure Speech (en-US-GuyNeural); existing English
                `_male` files are left alone unless --all is passed

Sources: board tiles / words / responses / conversations (vocabulary.json,
conversations.json) and the bundled sentences (lib/services/bundled_sentences*.dart).

Keys are read from environment variables only. Nothing is written to the repo.
  ADDIS_AI_API_KEY      Addis AI key (ADDIS_API_KEY, the Worker's name, also works)
  ADDIS_AI_URL          optional; defaults to the endpoint the Worker uses
  AZURE_SPEECH_KEY      Azure Speech resource key (English only)
  AZURE_SPEECH_REGION   Azure region, for example eastus

Usage:
  python3 scripts/generate_male_voices.py                         # dry run
  python3 scripts/generate_male_voices.py --run --lang am --limit 20
  python3 scripts/generate_male_voices.py --run --source sentences --lang om
  python3 scripts/generate_male_voices.py --run --all --only-file failed.txt

Only the Python standard library is used.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
VOCAB = ROOT / "assets" / "seed" / "vocabulary.json"
CONVERSATIONS = ROOT / "assets" / "seed" / "conversations.json"
AUDIO_ROOT = ROOT / "assets"

LANGS = ("am", "en", "om", "ti")

SENTENCES_AM = ROOT / "lib" / "services" / "bundled_sentences.dart"
SENTENCES_I18N = ROOT / "lib" / "services" / "bundled_sentences_i18n.dart"

# English only; am/om/ti use Addis AI so they match the server voice.
AZURE_VOICES = {
    "en": ("en-US", "en-US-GuyNeural"),
}

# Same endpoint and male voices as worker/tts.js.
ADDIS_URL = "https://api.addisassistant.com/api/v1/voice/generations"
ADDIS_VOICES = {"am": "am-nahom", "om": "om-bikila", "ti": "ti-berhane"}
MAX_ATTEMPTS = 3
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


def tile_sources() -> list[tuple[str, str, str]]:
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


_DART_ENTRY = re.compile(r"^\s*'((?:[^'\\]|\\.)*)'\s*:\s*'((?:[^'\\]|\\.)*)',?\s*$")


def _dart_unescape(v: str) -> str:
    return re.sub(r"\\(.)", r"\1", v)


def dart_map(path: Path, name: str) -> dict[str, str]:
    """Reads `const Map<String, String> <name> = { 'k': 'v', ... };` from a Dart file."""
    out: dict[str, str] = {}
    inside = False
    for line in path.read_text(encoding="utf-8").splitlines():
        if not inside:
            inside = re.search(rf"\b{name}\s*=\s*\{{", line) is not None
            continue
        if line.strip().startswith("};"):
            break
        m = _DART_ENTRY.match(line)
        if m:
            out[_dart_unescape(m.group(1))] = _dart_unescape(m.group(2))
    return out


def sentence_sources() -> list[tuple[str, str, str]]:
    """The bundled sentence clips: (lang, text, female path)."""
    audio = dart_map(SENTENCES_AM, "kBundledSentenceAudio")
    om = dart_map(SENTENCES_I18N, "kBundledSentenceOm")
    ti = dart_map(SENTENCES_I18N, "kBundledSentenceTi")
    out: list[tuple[str, str, str]] = []
    for am_text, am_path in audio.items():
        if (AUDIO_ROOT / am_path).exists():
            out.append(("am", am_text, am_path))
        for lang, texts in (("om", om), ("ti", ti)):
            text = (texts.get(am_text) or "").strip()
            path = am_path.replace("audio/am/", f"audio/{lang}/", 1)
            if text and (AUDIO_ROOT / path).exists():
                out.append((lang, text, path))
    return out


def clip_sources(source: str = "all") -> list[tuple[str, str, str]]:
    out: list[tuple[str, str, str]] = []
    if source in ("tiles", "all"):
        out += tile_sources()
    if source in ("sentences", "all"):
        out += sentence_sources()
    return out


def voice_text(text: str) -> str:
    """Text actually sent to the voice: drop notes in brackets like ` (dub)`
    and speak only the first of `/`-separated alternatives. App labels are
    not changed."""
    t = re.sub(r"\s*[(（][^)）]*[)）]", "", text)
    if "/" in t:
        t = t.split("/")[0]
    return re.sub(r"\s+", " ", t).strip() or text.strip()


def male_path(female: str) -> str | None:
    """`audio/<lang>/<name>.mp3` -> `audio/<lang>/<name>_male.mp3`."""
    if not female.startswith("audio/"):
        return None
    stem, dot, ext = female.rpartition(".")
    return f"{stem}_male.{ext}" if dot else None


def plan(
    langs: set[str],
    only_missing: bool,
    source: str = "all",
    only: set[str] | None = None,
) -> list[tuple[str, str, str]]:
    """(lang, text, male relative path) for each clip still to generate."""
    jobs = []
    seen = set()
    for lang, text, female in clip_sources(source):
        if lang not in langs:
            continue
        rel = male_path(female)
        if not rel or rel in seen:
            continue
        seen.add(rel)
        if only is not None and rel not in only:
            continue
        if lang == "en" and not only_missing and only is None:
            # Never overwrite the existing English male set by accident.
            continue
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


# ---- Port of worker/tts.js: spokenText, mp3Seconds, lengthMiss, generate ----

def spoken_text(text: str, lang: str) -> str:
    """A bare word makes the voice ramble or stop mid-word; send a sentence."""
    if re.search(r"[።፧!?.፨]$", text):
        return text
    return text + ("." if lang == "om" else "።")


_MP3_BITRATES = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
_MP3_RATES = [44100, 48000, 32000]


def mp3_seconds(b: bytes) -> float:
    """Length of an MPEG-1 Layer III file, counted from its frame headers."""
    i = 0
    if b[:3] == b"ID3" and len(b) >= 10:
        i = 10 + ((b[6] & 0x7F) << 21 | (b[7] & 0x7F) << 14 | (b[8] & 0x7F) << 7 | (b[9] & 0x7F))
    frames = 0
    rate = 44100
    while i + 4 <= len(b):
        if b[i] != 0xFF or (b[i + 1] & 0xFE) != 0xFA:
            i += 1
            continue
        kbps = _MP3_BITRATES[b[i + 2] >> 4] if (b[i + 2] >> 4) < len(_MP3_BITRATES) else 0
        r = (b[i + 2] >> 2) & 3
        rate_i = _MP3_RATES[r] if r < 3 else 0
        if not kbps or not rate_i:
            i += 1
            continue
        rate = rate_i
        size = (144000 * kbps) // rate + ((b[i + 2] >> 1) & 1)
        frames += 1
        i += size
    return frames * 1152 / rate


def _speech_units(text: str, lang: str) -> float:
    letters = len(re.sub(r"[\s\W_]", "", text))
    return max(1.0, letters / 2 if lang == "om" else letters)


def length_miss(seconds: float, text: str, lang: str) -> float:
    """How far a clip's length is from what the text should take; 0 = plausible."""
    units = _speech_units(text, lang)
    lo = max(0.45, 0.2 + 0.12 * units)
    hi = max(1.2, 0.2 + 0.5 * units)
    if seconds < lo:
        return lo - seconds
    if seconds > hi:
        return seconds - hi
    return 0.0


def _addis_once(text: str, lang: str, key: str, url: str) -> bytes:
    body = json.dumps({
        "text": text,
        "voice_id": ADDIS_VOICES[lang],
        "language": lang,
        "output_format": "mp3_44100",
        "client_request_id": str(uuid.uuid4()),
    }).encode("utf-8")
    req = urllib.request.Request(url, data=body, method="POST", headers={
        "x-api-key": key,
        "Content-Type": "application/json",
        "User-Agent": "aac-voice-generator",
    })
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            reply = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read()[:200].decode("utf-8", "replace")
        raise ValueError(f"voice service failed ({exc.code}): {detail}") from None
    meta = reply.get("data") or reply
    audio = meta.get("audio")
    if isinstance(audio, str) and "base64," in audio:
        return base64.b64decode(audio[audio.index("base64,") + 7:])
    if meta.get("audio_url"):
        with urllib.request.urlopen(meta["audio_url"], timeout=90) as resp:
            return resp.read()
    raise ValueError("voice service returned no audio (keys: " + ",".join(meta.keys()) + ")")


def addis_tts(text: str, lang: str, key: str, url: str) -> bytes:
    """Generates up to MAX_ATTEMPTS times and keeps the clip whose length fits
    the text best, as the Worker does."""
    spoken = spoken_text(text, lang)
    best: tuple[float, bytes] | None = None
    for attempt in range(1, MAX_ATTEMPTS + 1):
        try:
            audio = _addis_once(spoken, lang, key, url)
        except (urllib.error.URLError, ValueError, OSError):
            if best is None and attempt == MAX_ATTEMPTS:
                raise
            if best is None:
                time.sleep(2 * attempt)
                continue
            break
        if not audio:
            continue
        miss = length_miss(mp3_seconds(audio), text, lang)
        if best is None or miss < best[0]:
            best = (miss, audio)
        if miss == 0:
            break
    if best is None:
        raise ValueError("empty audio returned")
    if best[0] > 0:
        print(f"    note: length still off by {best[0]:.2f}s after {MAX_ATTEMPTS} tries", file=sys.stderr)
    return best[1]


def addis_key() -> str | None:
    return os.environ.get("ADDIS_AI_API_KEY") or os.environ.get("ADDIS_API_KEY")


def key_status() -> dict[str, bool]:
    return {
        "AZURE_SPEECH_KEY": bool(os.environ.get("AZURE_SPEECH_KEY")),
        "AZURE_SPEECH_REGION": bool(os.environ.get("AZURE_SPEECH_REGION")),
        "ADDIS_AI_API_KEY/ADDIS_API_KEY": bool(addis_key()),
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--run", action="store_true", help="generate files (default is a dry run)")
    ap.add_argument("--lang", action="append", choices=LANGS, help="limit to a language (repeatable)")
    ap.add_argument("--limit", type=int, default=0, help="stop after N clips")
    ap.add_argument("--all", action="store_true",
                    help="regenerate clips that already exist (am/om/ti; English needs --only-file)")
    ap.add_argument("--source", choices=("tiles", "sentences", "all"), default="all")
    ap.add_argument("--pause", type=float, default=0.4, help="seconds between requests")
    ap.add_argument("--only-file", type=Path,
                    help="file listing male clip paths (audio/<lang>/<name>_male.mp3) to limit to")
    args = ap.parse_args()

    langs = set(args.lang or LANGS)
    only = None
    if args.only_file:
        only = {
            ln.strip().removeprefix("assets/").replace("\\", "/")
            for ln in args.only_file.read_text(encoding="utf-8").splitlines()
            if ln.strip()
        }
    jobs = plan(langs, only_missing=not args.all, source=args.source, only=only)
    if args.limit:
        jobs = jobs[: args.limit]

    changed = sorted({(lang, text, voice_text(text)) for lang, text, _ in jobs if voice_text(text) != text})
    if changed:
        print(f"Texts cleaned before sending to the voice ({len(changed)}):")
        for lang, before, after in changed:
            print(f"  [{lang}] {before!r} -> {after!r}")

    # Size estimate from the existing English male set.
    en_male = list((AUDIO_ROOT / "audio" / "en").glob("*_male.mp3"))
    avg = sum(f.stat().st_size for f in en_male) / len(en_male) if en_male else 22_000

    keys = key_status()
    print("Keys present:", ", ".join(f"{k}={'yes' if v else 'no'}" for k, v in keys.items()))
    per_lang: dict[str, int] = {}
    for lang, _, _ in jobs:
        per_lang[lang] = per_lang.get(lang, 0) + 1
    print("Clips to generate:", per_lang or "none", f"(total {len(jobs)})")
    by_src: dict[tuple[str, str], int] = {}
    for lang, _, rel in jobs:
        kind = "sentences" if "/sent_" in rel else "tiles"
        by_src[(lang, kind)] = by_src.get((lang, kind), 0) + 1
    for (lang, kind), n in sorted(by_src.items()):
        print(f"  {lang:2} {kind:9} {n}")
    print(f"Estimated size: {len(jobs) * avg / 1e6:.1f} MB "
          f"(avg {avg / 1000:.1f} KB per clip from {len(en_male)} English male clips)")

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
                key = addis_key()
                url = os.environ.get("ADDIS_AI_URL") or ADDIS_URL
                if not key:
                    print("Missing ADDIS_AI_API_KEY (or ADDIS_API_KEY)", file=sys.stderr)
                    return 2
                audio = addis_tts(voice_text(text), lang, key, url)
            if not audio:
                raise ValueError("empty audio returned")
            tmp = out.with_suffix(".tmp")
            tmp.write_bytes(audio)
            tmp.replace(out)
            print(f"[{n}/{len(jobs)}] ok  {rel}")
        except (urllib.error.URLError, ValueError, OSError) as exc:
            failures.append(rel)
            print(f"[{n}/{len(jobs)}] FAIL {rel}: {exc}", file=sys.stderr)
        if args.pause:
            time.sleep(args.pause)
    if failures:
        fail_file = ROOT / "build" / "male_voice_failures.txt"
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text("\n".join(failures) + "\n", encoding="utf-8")
        print(f"{len(failures)} failed; listed in {fail_file} "
              f"(rerun with --run --all --only-file {fail_file.relative_to(ROOT)})", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
