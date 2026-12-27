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
import shutil
import subprocess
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
BACKUP_ROOT = ROOT / "build" / "audio_backup"
AUDIT_LOG = ROOT / "build" / "generation_audit.jsonl"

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
ADDIS_FEMALE_VOICES = {"am": "am-hamen", "om": "om-ayyaantuu", "ti": "ti-freweyni"}
MAX_ATTEMPTS = 2
AZURE_FORMAT = "audio-24khz-96kbitrate-mono-mp3"


class FatalAddisError(RuntimeError):
    """Non-retryable API error (402 insufficient credits, 401/403 auth)."""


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
    if CONVERSATIONS.exists():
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
    """`audio/<lang>/<name>.mp3` -> `audio/<lang>/<name>_male.mp3` (or `audio/am_male/` for `am`)."""
    if not female.startswith("audio/"):
        return None
    mapped = female.replace("audio/am/", "audio/am_male/", 1) if female.startswith("audio/am/") else female
    stem, dot, ext = mapped.rpartition(".")
    return f"{stem}_male.{ext}" if dot else None


def plan(
    langs: set[str],
    only_missing: bool,
    source: str = "all",
    only: set[str] | None = None,
    gender: str = "male",
) -> list[tuple[str, str, str]]:
    """(lang, text, target relative path) for each clip still to generate."""
    jobs = []
    seen = set()
    for lang, text, female in clip_sources(source):
        if lang not in langs:
            continue
        rel = male_path(female) if gender == "male" else female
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


def female_path_for(rel: str) -> str:
    """`audio/<lang>/<name>_male.mp3` (or `audio/am_male/`) -> `audio/<lang>/<name>.mp3`."""
    base = rel.replace("audio/am_male/", "audio/am/", 1) if rel.startswith("audio/am_male/") else rel
    return re.sub(r"_male(\.[^.]+)$", r"\1", base)


def probe_mp3_metrics(audio_bytes: bytes) -> dict:
    """Validate MP3 bytes via ffprobe + ffmpeg volumedetect (returns dict)."""
    has_hdr = (
        audio_bytes[:3] == b"ID3"
        or (len(audio_bytes) >= 2 and audio_bytes[0] == 0xFF and (audio_bytes[1] & 0xE0) == 0xE0)
    )
    if len(audio_bytes) < 512 or not has_hdr:
        return {"ok": False, "reason": "invalid_mp3_header_or_tiny", "dur": 0.0}
    if not shutil.which("ffmpeg"):
        sec = mp3_seconds(audio_bytes)
        return {"ok": sec >= 0.25, "reason": None if sec >= 0.25 else f"too_short({sec:.2f}s)", "dur": sec, "max_db": None, "mean_db": None}
    proc = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostdin", "-v", "info", "-i", "pipe:0", "-af", "volumedetect", "-f", "null", "-"],
        input=audio_bytes,
        capture_output=True,
    )
    err = proc.stderr.decode("utf-8", errors="replace")
    if proc.returncode != 0:
        return {"ok": False, "reason": f"ffmpeg_decode_fail({proc.returncode})", "dur": 0.0}
    samples = re.findall(r"n_samples:\s*(\d+)", err)
    if not samples or int(samples[-1]) <= 0:
        return {"ok": False, "reason": "zero_samples", "dur": 0.0}
    dur_m = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", err)
    dur = (int(dur_m.group(1)) * 3600 + int(dur_m.group(2)) * 60 + float(dur_m.group(3))) if dur_m else mp3_seconds(audio_bytes)
    max_m = re.search(r"max_volume:\s*(-?[\d.]+)\s*dB", err)
    mean_m = re.search(r"mean_volume:\s*(-?[\d.]+)\s*dB", err)
    max_db = float(max_m.group(1)) if max_m else None
    mean_db = float(mean_m.group(1)) if mean_m else None
    if dur < 0.25:
        return {"ok": False, "reason": f"too_short({dur:.2f}s)", "dur": dur, "max_db": max_db, "mean_db": mean_db}
    if max_db is not None and max_db < -30.0:
        return {"ok": False, "reason": f"near_silent(max={max_db}dB)", "dur": dur, "max_db": max_db, "mean_db": mean_db}
    if mean_db is not None and mean_db < -45.0:
        return {"ok": False, "reason": f"very_quiet(mean={mean_db}dB)", "dur": dur, "max_db": max_db, "mean_db": mean_db}
    return {"ok": True, "reason": None, "dur": round(dur, 3), "max_db": max_db, "mean_db": mean_db}


def probe_file_duration(path: Path) -> float | None:
    if not path.exists() or not shutil.which("ffprobe"):
        return None
    r = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=duration", "-of", "default=nw=1:nk=1", str(path)],
        capture_output=True, text=True, timeout=15,
    )
    try:
        d = float(r.stdout.strip())
        return d if d > 0 else None
    except ValueError:
        return None


def pair_length_miss(dur: float, text: str, lang: str, ref_dur: float | None, is_conv: bool) -> tuple[float, str | None]:
    """Check clip duration against reference female clip (preferred) or syllable heuristic."""
    base_miss = length_miss(dur, text, lang)
    if ref_dur and ref_dur >= 0.45:
        ratio = dur / ref_dur
        diff = dur - ref_dur
        # Conversations can legitimately run ~0.45x-1.35x because female narrator reads slowly.
        if is_conv:
            if ratio > 1.65 and diff > 1.2:
                return (diff, f"conv_too_long(m={dur:.2f}s,f={ref_dur:.2f}s,{ratio:.2f}x)")
            if ratio < 0.40 and diff < -1.5:
                return (abs(diff), f"conv_too_short(m={dur:.2f}s,f={ref_dur:.2f}s,{ratio:.2f}x)")
            return (0.0, None)
        if ratio > 1.70 and diff > 0.55:
            return (diff, f"too_long(m={dur:.2f}s,f={ref_dur:.2f}s,{ratio:.2f}x)")
        if ratio < 0.52 and diff < -0.45:
            return (abs(diff), f"too_short(m={dur:.2f}s,f={ref_dur:.2f}s,{ratio:.2f}x)")
        return (0.0, None)
    if base_miss > 0:
        return (base_miss, f"length_miss({base_miss:.2f}s,dur={dur:.2f}s)")
    return (0.0, None)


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


def _addis_once(
    text: str,
    lang: str,
    key: str,
    url: str,
    voice_id: str,
    client_request_id: str,
) -> tuple[bytes, float | None]:
    body = json.dumps({
        "text": text,
        "voice_id": voice_id,
        "language": lang,
        "output_format": "mp3_44100",
        "client_request_id": client_request_id,
    }, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(url, data=body, method="POST", headers={
        "x-api-key": key,
        "Content-Type": "application/json; charset=utf-8",
        "User-Agent": "aac-voice-generator",
    })
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            reply = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read()[:300].decode("utf-8", "replace")
        low = detail.lower()
        if exc.code in (401, 402, 403) or "insufficient" in low or "credit" in low:
            raise FatalAddisError(f"STOP ({exc.code}): {detail}") from None
        raise ValueError(f"voice service failed ({exc.code}): {detail}") from None
    meta = reply.get("data") or reply
    usage = meta.get("usage") or {}
    credits_left = usage.get("credits_remaining")
    credits_val = float(credits_left) if credits_left is not None else None
    audio = meta.get("audio")
    if isinstance(audio, str) and "base64," in audio:
        return base64.b64decode(audio[audio.index("base64,") + 7:]), credits_val
    if meta.get("audio_url"):
        with urllib.request.urlopen(meta["audio_url"], timeout=90) as resp:
            return resp.read(), credits_val
    raise ValueError("voice service returned no audio (keys: " + ",".join(meta.keys()) + ")")


def addis_tts(
    text: str,
    lang: str,
    key: str,
    url: str,
    *,
    voice_id: str | None = None,
    max_attempts: int = MAX_ATTEMPTS,
    ref_dur: float | None = None,
    is_conv: bool = False,
) -> tuple[bytes, dict]:
    """Generates up to max_attempts times, stops immediately on fatal auth/402
    errors, reuses client_request_id on transient network retries, and validates
    each output via ffmpeg before returning."""
    spoken = spoken_text(text, lang)
    vid = voice_id or ADDIS_VOICES[lang]
    best: tuple[float, bytes, dict] | None = None
    attempts_used = 0
    credits_left: float | None = None

    for attempt in range(1, max_attempts + 1):
        req_id = str(uuid.uuid4())
        audio = None
        for net_try in range(2):
            try:
                attempts_used += 1
                audio, c_left = _addis_once(spoken, lang, key, url, vid, req_id)
                if c_left is not None:
                    credits_left = c_left
                break
            except FatalAddisError:
                raise
            except (urllib.error.URLError, ValueError, OSError) as exc:
                if net_try == 0 and isinstance(exc, (urllib.error.URLError, OSError)):
                    time.sleep(2)
                    continue
                if best is None and attempt == max_attempts:
                    raise
                if best is None:
                    time.sleep(2 * attempt)
                break
        if not audio:
            continue
        metrics = probe_mp3_metrics(audio)
        if not metrics["ok"]:
            miss = 99.0 + float(metrics["dur"] or 0.0)
            note = metrics["reason"]
        else:
            miss, note = pair_length_miss(metrics["dur"], text, lang, ref_dur, is_conv)
        info = {
            **metrics,
            "miss": round(miss, 3),
            "note": note,
            "attempts": attempts_used,
            "credits_remaining": credits_left,
            "voice_id": vid,
            "ref_dur": round(ref_dur, 3) if ref_dur else None,
        }
        if best is None or miss < best[0]:
            best = (miss, audio, info)
        if miss == 0.0:
            break
    if best is None:
        raise ValueError("empty audio returned")
    if not best[2]["ok"]:
        raise ValueError(f"audio validation failed after {attempts_used} attempts: {best[2]['note']}")
    if best[0] > 0:
        print(f"    note: suspect after {attempts_used} tries ({best[2]['note']})", file=sys.stderr)
    return best[1], best[2]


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
    ap.add_argument("--gender", choices=("male", "female"), default="male", help="which voice set to generate")
    ap.add_argument("--limit", type=int, default=0, help="stop after N clips")
    ap.add_argument("--all", action="store_true",
                    help="regenerate clips that already exist (am/om/ti; English needs --only-file)")
    ap.add_argument("--source", choices=("tiles", "sentences", "all"), default="all")
    ap.add_argument("--pause", type=float, default=0.4, help="seconds between requests")
    ap.add_argument("--max-attempts", type=int, default=MAX_ATTEMPTS,
                    help=f"max paid attempts per clip if validation/duration fails (default {MAX_ATTEMPTS})")
    ap.add_argument("--no-dedup", action="store_true", help="disable free local copying of duplicate spoken texts")
    ap.add_argument("--only-file", type=Path,
                    help="file listing clip paths (audio/<lang>/<name>[_male].mp3) to limit to")
    args = ap.parse_args()

    langs = set(args.lang or LANGS)
    only = None
    if args.only_file:
        only = {
            ln.strip().removeprefix("assets/").replace("\\", "/")
            for ln in args.only_file.read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.strip().startswith("#")
        }
    jobs = plan(langs, only_missing=not args.all, source=args.source, only=only, gender=args.gender)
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
    print(f"Gender: {args.gender}, max attempts/clip: {args.max_attempts}, dedup: {not args.no_dedup}")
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

    AUDIT_LOG.parent.mkdir(parents=True, exist_ok=True)
    failures: list[str] = []
    suspects: list[str] = []
    dedup_cache: dict[tuple[str, str], Path] = {}
    copied_free = 0
    total_dur_s = 0.0
    stopped_fatal = False

    for n, (lang, text, rel) in enumerate(jobs, 1):
        out = AUDIO_ROOT / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        vt = voice_text(text)
        sp_key = (lang, spoken_text(vt, lang))

        # Free copy when identical spoken text was already freshly verified in this run.
        if not args.no_dedup and lang != "en" and sp_key in dedup_cache:
            src_file = dedup_cache[sp_key]
            if src_file.exists():
                if out.exists() and out.stat().st_size > 0:
                    bak = BACKUP_ROOT / rel
                    bak.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(out, bak)
                tmp = out.with_suffix(".tmp")
                shutil.copy2(src_file, tmp)
                tmp.replace(out)
                copied_free += 1
                print(f"[{n}/{len(jobs)}] dup {rel} (copied free from {src_file.name})")
                with AUDIT_LOG.open("a", encoding="utf-8") as af:
                    af.write(json.dumps({"rel": rel, "lang": lang, "text": vt, "status": "copied_free", "from": src_file.name}, ensure_ascii=False) + "\n")
                continue

        try:
            info: dict = {}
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
                vid = ADDIS_VOICES[lang] if args.gender == "male" else ADDIS_FEMALE_VOICES[lang]
                ref_dur = None
                if args.gender == "male":
                    fem_rel = female_path_for(rel)
                    ref_dur = probe_file_duration(AUDIO_ROOT / fem_rel)
                is_conv = "/conv_" in rel
                audio, info = addis_tts(
                    vt, lang, key, url,
                    voice_id=vid,
                    max_attempts=args.max_attempts,
                    ref_dur=ref_dur,
                    is_conv=is_conv,
                )
            if not audio:
                raise ValueError("empty audio returned")
            if out.exists() and out.stat().st_size > 0:
                bak = BACKUP_ROOT / rel
                bak.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(out, bak)
            tmp = out.with_suffix(".tmp")
            tmp.write_bytes(audio)
            tmp.replace(out)

            status = "suspect" if info.get("miss", 0) > 0 else "ok"
            if status == "suspect":
                suspects.append(f"{rel}\t{info.get('note')}\t{vt}")
            elif not args.no_dedup and lang != "en":
                dedup_cache[sp_key] = out

            dur = float(info.get("dur") or 0.0)
            total_dur_s += dur
            cred = info.get("credits_remaining")
            cred_s = f" cred={cred:.2f}" if cred is not None else ""
            note_s = f" [{info.get('note')}]" if info.get("note") else ""
            print(f"[{n}/{len(jobs)}] {status:7} {rel} {dur:.2f}s tries={info.get('attempts',1)}{cred_s}{note_s}")
            with AUDIT_LOG.open("a", encoding="utf-8") as af:
                af.write(json.dumps({"rel": rel, "lang": lang, "gender": args.gender, "text": vt, "status": status, **info}, ensure_ascii=False) + "\n")
        except FatalAddisError as exc:
            stopped_fatal = True
            failures.append(rel)
            print(f"\n[{n}/{len(jobs)}] FATAL {rel}: {exc}", file=sys.stderr)
            print("Stopping immediately to prevent wasted retries or charges.", file=sys.stderr)
            break
        except (urllib.error.URLError, ValueError, OSError) as exc:
            failures.append(rel)
            print(f"[{n}/{len(jobs)}] FAIL {rel}: {exc}", file=sys.stderr)
            with AUDIT_LOG.open("a", encoding="utf-8") as af:
                af.write(json.dumps({"rel": rel, "lang": lang, "gender": args.gender, "text": vt, "status": "fail", "error": str(exc)}, ensure_ascii=False) + "\n")
        if args.pause:
            time.sleep(args.pause)

    print(f"\nSummary: generated audio={total_dur_s/60:.2f} min, free_copies={copied_free}, suspects={len(suspects)}, failures={len(failures)}")
    if suspects:
        sus_file = ROOT / "build" / "male_voice_suspects.txt"
        sus_file.write_text("\n".join(suspects) + "\n", encoding="utf-8")
        print(f"Suspect clips saved to {sus_file} (listen before accepting!)", file=sys.stderr)
    if failures:
        fail_file = ROOT / "build" / "male_voice_failures.txt"
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text("\n".join(failures) + "\n", encoding="utf-8")
        print(f"{len(failures)} failed; listed in {fail_file}", file=sys.stderr)
        return 3 if stopped_fatal else 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
