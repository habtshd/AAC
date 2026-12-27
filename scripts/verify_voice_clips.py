#!/usr/bin/env python3
"""Verify generated male voice clips.

For every `assets/audio/<lang>/*_male.mp3` clip:
  1. File checks: exists, not empty, decodes with ffprobe.
  2. Silence check: mean volume with ffmpeg volumedetect (silent if below -50 dB).
  3. Length check: not shorter than a minimum for the text length (cut-off clips).
  4. Transcript check (am and en only, Azure speech-to-text): the transcript is
     compared to the expected text, and fails below a similarity threshold.
     Oromo and Tigrigna have no speech-to-text check here; they get file checks only.

Keys come from environment variables (AZURE_SPEECH_KEY, AZURE_SPEECH_REGION).
Only the Python standard library is used. ffmpeg and ffprobe must be installed.

Usage:
  python3 scripts/verify_voice_clips.py                 # everything
  python3 scripts/verify_voice_clips.py --no-stt        # file checks only
  python3 scripts/verify_voice_clips.py --report out.md # write a markdown report
Exit code 1 if any clip fails.
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

from generate_male_voices import clip_sources, male_path

ROOT = Path(__file__).resolve().parent.parent
AUDIO_ROOT = ROOT / "assets" / "audio"
LANGS = ("am", "en", "om", "ti")
STT_LOCALE = {"am": "am-ET", "en": "en-US"}
SIMILARITY_MIN = 0.75
SILENCE_DB = -50.0


def expected_texts() -> dict[str, str]:
    """Map each male clip path -> expected text, using the generator's clip list."""
    out: dict[str, str] = {}
    for lang, text, female in clip_sources():
        rel = male_path(female)
        if rel:
            out.setdefault(rel, text)
    return out


def normalise(text: str) -> str:
    text = re.sub(r"[^\w\s]", " ", text.lower())
    return re.sub(r"\s+", " ", text).strip()


def probe_duration(path: Path) -> float | None:
    try:
        res = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "format=duration",
             "-of", "default=nw=1:nk=1", str(path)],
            capture_output=True, text=True, check=True,
        )
        return float(res.stdout.strip())
    except (subprocess.CalledProcessError, ValueError, FileNotFoundError):
        return None


def mean_volume(path: Path) -> float | None:
    res = subprocess.run(
        ["ffmpeg", "-hide_banner", "-i", str(path), "-af", "volumedetect", "-f", "null", "-"],
        capture_output=True, text=True,
    )
    m = re.search(r"mean_volume:\s*(-?[\d.]+)\s*dB", res.stderr)
    return float(m.group(1)) if m else None


def to_wav16k(path: Path, wav: Path) -> bool:
    res = subprocess.run(
        ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", str(path),
         "-ac", "1", "-ar", "16000", "-sample_fmt", "s16", str(wav)],
        capture_output=True,
    )
    return res.returncode == 0 and wav.exists()


def azure_transcribe(wav: Path, locale: str, key: str, region: str) -> str:
    url = (f"https://{region}.stt.speech.microsoft.com/speech/recognition/"
           f"conversation/cognitiveservices/v1?language={locale}&format=detailed")
    req = urllib.request.Request(
        url,
        data=wav.read_bytes(),
        method="POST",
        headers={
            "Ocp-Apim-Subscription-Key": key,
            "Content-Type": "audio/wav; codecs=audio/pcm; samplerate=16000",
            "Accept": "application/json",
            "User-Agent": "aac-voice-verifier",
        },
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        body = json.loads(resp.read().decode("utf-8"))
    if body.get("RecognitionStatus") not in (None, "Success"):
        return ""
    nbest = body.get("NBest") or []
    if nbest:
        return nbest[0].get("Display", "") or ""
    return body.get("DisplayText", "") or ""


def check_clip(rel: str, text: str, use_stt: bool, key: str | None, region: str | None) -> dict:
    path = ROOT / "assets" / rel
    lang = rel.split("/")[1]
    if lang == "am_male":
        lang = "am"
    result = {"file": rel, "lang": lang, "text": text, "problems": [], "transcript": None, "similarity": None}
    if not path.exists() or path.stat().st_size == 0:
        result["problems"].append("missing or empty file")
        return result
    duration = probe_duration(path)
    if duration is None:
        result["problems"].append("cannot decode (ffprobe failed)")
        return result
    minimum = max(0.3, 0.04 * len(text))
    if duration < minimum:
        result["problems"].append(f"too short ({duration:.2f}s, expected >= {minimum:.2f}s): possibly cut off")
    volume = mean_volume(path)
    if volume is None or volume < SILENCE_DB:
        result["problems"].append(f"silent or near-silent (mean {volume} dB)")

    if use_stt and lang in STT_LOCALE and key and region:
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp) / "clip.wav"
            if not to_wav16k(path, wav):
                result["problems"].append("ffmpeg could not convert for transcription")
            else:
                try:
                    transcript = azure_transcribe(wav, STT_LOCALE[lang], key, region)
                except Exception as exc:  # network or auth failure
                    result["problems"].append(f"transcription failed: {exc}")
                    transcript = None
                if transcript is not None:
                    result["transcript"] = transcript
                    score = difflib.SequenceMatcher(None, normalise(text), normalise(transcript)).ratio()
                    result["similarity"] = round(score, 3)
                    if score < SIMILARITY_MIN:
                        result["problems"].append(f"transcript mismatch ({score:.2f} < {SIMILARITY_MIN})")
    elif lang in ("om", "ti"):
        result["note"] = "no speech-to-text check for this language; file checks only"
    return result


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--no-stt", action="store_true", help="skip transcription")
    ap.add_argument("--report", help="write a markdown report to this path")
    args = ap.parse_args()

    if subprocess.run(["ffmpeg", "-version"], capture_output=True).returncode != 0:
        print("ffmpeg is required", file=sys.stderr)
        return 2

    key = os.environ.get("AZURE_SPEECH_KEY")
    region = os.environ.get("AZURE_SPEECH_REGION")
    use_stt = not args.no_stt
    if use_stt and not (key and region):
        print("Note: AZURE_SPEECH_KEY / AZURE_SPEECH_REGION not set; transcription skipped.")
        use_stt = False

    expected = expected_texts()
    results = []
    for rel, text in sorted(expected.items()):
        if not (ROOT / "assets" / rel).exists():
            continue  # only verify clips that were generated
        results.append(check_clip(rel, text, use_stt, key, region))

    failed = [r for r in results if r["problems"]]
    lines = [f"Checked {len(results)} male clips; {len(failed)} failed.", ""]
    for r in failed:
        lines.append(f"FAIL {r['file']} [{r['text']}]: {'; '.join(r['problems'])}")
    print("\n".join(lines))

    if args.report:
        md = ["# Male voice clip verification", "", f"Checked {len(results)} clips; {len(failed)} failed.", "",
              "| File | Lang | Expected | Transcript | Similarity | Problems |", "| --- | --- | --- | --- | --- | --- |"]
        for r in results:
            md.append("| {f} | {l} | {t} | {tr} | {s} | {p} |".format(
                f=r["file"], l=r["lang"], t=r["text"], tr=r.get("transcript") or "",
                s=r.get("similarity") if r.get("similarity") is not None else "",
                p="; ".join(r["problems"]) or "ok"))
        Path(args.report).write_text("\n".join(md) + "\n", encoding="utf-8")
        print(f"Report written to {args.report}")

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
