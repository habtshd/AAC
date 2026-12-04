"""Generates offline Amharic conversation MP3 clips for assets/seed/conversations.json
using Google Translate Amharic TTS (tl=am) — the exact same technology and voice
used for assets/audio/am/sent_*.mp3.

- speaker == "mom": Google Translate Amharic TTS (tl=am) at 24 kHz / 64 kbps mono MP3.
- speaker == "me" ("You"): Google Translate Amharic TTS (tl=am) shaped into a natural
  child boy voice via Praat PSOLA (Change gender: formant_ratio=1.06, median_f0=195 Hz,
  duration_factor=0.96) and encoded at 24 kHz / 64 kbps mono MP3.

Does NOT use Addis AI or Microsoft TTS.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import re
import shutil
import subprocess
import tempfile
import urllib.parse
from pathlib import Path

import httpx
import parselmouth
from parselmouth.praat import call

from tts_pipeline import count_mpeg_frames, validate_mp3_bytes

ROOT = Path(__file__).resolve().parent.parent
CONVERSATIONS_PATH = ROOT / "assets" / "seed" / "conversations.json"
OUT_DIR = ROOT / "assets" / "audio" / "am"

GOOGLE_TTS_URL = (
    "https://translate.google.com/translate_tts?ie=UTF-8&q={q}&tl=am&client=tw-ob"
)
USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

# Natural young boy / male PSOLA shaping parameters applied on top of Google tl=am
CHILD_BOY_FORMANT_RATIO = 0.895
CHILD_BOY_MEDIAN_F0_HZ = 148.0
CHILD_BOY_PITCH_RANGE_FACTOR = 0.92
CHILD_BOY_DURATION_FACTOR = 1.0


def find_ffmpeg() -> str:
    """Locates ffmpeg executable on PATH or known local installation directories."""
    on_path = shutil.which("ffmpeg")
    if on_path:
        return on_path
    candidates = [
        Path(
            r"C:\Users\habts\.gemini\antigravity\brain\0bbc95a3-dbdd-41c8-8293-42a4199b77e2\scratch\opt\node_modules\ffmpeg-static\ffmpeg.exe"
        ),
        Path(r"C:\Program Files\Wondershare\drfone\ffmpeg.exe"),
    ]
    for cand in candidates:
        if cand.exists():
            return str(cand)
    raise FileNotFoundError("Could not find ffmpeg.exe on PATH or known locations.")


def prepare_amharic_prosody(text_am: str) -> str:
    """Prepares Amharic text for natural Google TTS pacing without altering stored JSON."""
    s = re.sub(r"\s*\([^)]*\)", "", text_am)
    s = s.replace("-", " ")
    s = (
        s.replace("፤", ". ")
        .replace("፣", ", ")
        .replace("…", ". ")
        .replace("።", ".")
        .replace("—", ", ")
    )
    s = re.sub(r"\.\s*\.", ".", s)
    s = re.sub(r"\s+([,.!?])", r"\1", s)
    s = re.sub(r"([,.!?])([^\s.!?])", r"\1 \2", s)
    return re.sub(r"\s+", " ", s).strip()


def shape_child_boy_voice(raw_mp3: bytes, ffmpeg_exe: str) -> bytes:
    """Shapes Google tl=am MP3 into a natural child boy voice at 24 kHz / 64 kbps."""
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        in_mp3 = tmp / "in.mp3"
        in_wav = tmp / "in.wav"
        out_wav = tmp / "out.wav"
        out_mp3 = tmp / "out.mp3"

        in_mp3.write_bytes(raw_mp3)
        subprocess.run(
            [ffmpeg_exe, "-y", "-i", str(in_mp3), "-ar", "24000", "-ac", "1", str(in_wav)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

        snd = parselmouth.Sound(str(in_wav))
        changed = call(
            snd,
            "Change gender",
            75.0,
            600.0,
            CHILD_BOY_FORMANT_RATIO,
            CHILD_BOY_MEDIAN_F0_HZ,
            CHILD_BOY_PITCH_RANGE_FACTOR,
            CHILD_BOY_DURATION_FACTOR,
        )
        changed.save(str(out_wav), "WAV")

        subprocess.run(
            [
                ffmpeg_exe,
                "-y",
                "-i",
                str(out_wav),
                "-ar",
                "24000",
                "-b:a",
                "64k",
                "-ac",
                "1",
                str(out_mp3),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        shaped = out_mp3.read_bytes()
        validate_mp3_bytes(shaped, min_bytes=1500, min_frames=10)
        return shaped


async def synthesize_google_tts(
    client: httpx.AsyncClient,
    text: str,
    *,
    max_retries: int = 4,
) -> bytes:
    """Fetches and validates MP3 bytes from Google Translate Amharic TTS."""
    url = GOOGLE_TTS_URL.format(q=urllib.parse.quote(text))
    last_err: Exception | None = None
    for attempt in range(1, max_retries + 1):
        try:
            resp = await client.get(url, headers={"User-Agent": USER_AGENT})
            if resp.status_code == 200:
                data = resp.content
                validate_mp3_bytes(data, min_bytes=1500, min_frames=10)
                if count_mpeg_frames(data) < 10:
                    raise RuntimeError("Insufficient MPEG frames")
                return data
            if resp.status_code == 429:
                await asyncio.sleep(1.5 * attempt)
                continue
            last_err = RuntimeError(f"HTTP {resp.status_code}")
        except Exception as exc:
            last_err = exc
        if attempt < max_retries:
            await asyncio.sleep(0.5 * (2 ** (attempt - 1)))
    raise RuntimeError(
        f"Google TTS failed after {max_retries} attempts for {text!r}: {last_err}"
    )


async def generate_all(
    *,
    overwrite: bool = False,
    speaker_filter: str = "all",
    concurrency: int = 4,
) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    ffmpeg_exe = find_ffmpeg()
    data = json.loads(CONVERSATIONS_PATH.read_text(encoding="utf-8"))
    stories = data.get("conversations", [])

    jobs: list[tuple[dict, str, str, str, str, Path]] = []
    expected_files: set[str] = set()
    for story in stories:
        story_id = story["id"]
        for idx, turn in enumerate(story.get("turns", [])):
            stem = f"{story_id}_t{idx:02d}"
            filename = f"{stem}.mp3"
            expected_files.add(filename)
            rel_path = f"audio/am/{filename}"
            out_file = OUT_DIR / filename
            speaker = (turn.get("speaker") or "mom").strip()
            raw_am = (turn.get("text_am") or "").strip()
            if not raw_am:
                raise ValueError(f"Empty text_am for {stem}")
            spoken_am = prepare_amharic_prosody(raw_am)
            jobs.append((turn, speaker, stem, rel_path, spoken_am, out_file))

    for existing in OUT_DIR.glob("conv_*.mp3"):
        if existing.name not in expected_files:
            existing.unlink()

    counters = {"gen": 0, "skip": 0, "fail": 0, "total": len(jobs)}
    print(
        f"Planned Google Amharic conversation clips: {len(jobs)} "
        f"(speaker_filter={speaker_filter}, mom=tl=am, "
        f"me=tl=am+child_boy[formant={CHILD_BOY_FORMANT_RATIO}, f0={CHILD_BOY_MEDIAN_F0_HZ}Hz])",
        flush=True,
    )

    sem = asyncio.Semaphore(concurrency)
    dsp_sem = asyncio.Semaphore(min(concurrency, os.cpu_count() or 4))
    async with httpx.AsyncClient(timeout=20.0, follow_redirects=True) as client:

        async def process(
            turn: dict,
            speaker: str,
            stem: str,
            rel_path: str,
            spoken_am: str,
            out_file: Path,
        ) -> None:
            should_regen = overwrite and (speaker_filter == "all" or speaker == speaker_filter)
            if not should_regen and out_file.exists():
                try:
                    raw = out_file.read_bytes()
                    validate_mp3_bytes(raw, min_bytes=1500, min_frames=10)
                    turn["audio_am"] = rel_path
                    counters["skip"] += 1
                    return
                except Exception:
                    pass

            try:
                async with sem:
                    audio_bytes = await synthesize_google_tts(client, spoken_am)
                    await asyncio.sleep(0.1)

                if speaker != "mom":
                    async with dsp_sem:
                        audio_bytes = await asyncio.to_thread(
                            shape_child_boy_voice, audio_bytes, ffmpeg_exe
                        )

                tmp_path = out_file.with_suffix(".mp3.tmp")
                tmp_path.write_bytes(audio_bytes)
                tmp_path.replace(out_file)
                turn["audio_am"] = rel_path
                counters["gen"] += 1
                done = counters["gen"] + counters["skip"]
                if done % 20 == 0 or done == counters["total"]:
                    print(
                        f"[{done}/{counters['total']}] gen={counters['gen']} "
                        f"skip={counters['skip']} fail={counters['fail']}",
                        flush=True,
                    )
            except Exception as exc:
                counters["fail"] += 1
                print(f"FAILED {stem} ({spoken_am!r}): {exc}", flush=True)

        await asyncio.gather(*(process(*job) for job in jobs))

    print(
        f"Summary: gen={counters['gen']} skip={counters['skip']} "
        f"fail={counters['fail']} total={counters['total']}",
        flush=True,
    )
    if counters["fail"] > 0:
        raise SystemExit(1)

    CONVERSATIONS_PATH.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Updated {CONVERSATIONS_PATH} with audio_am paths for all {len(jobs)} turns.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Regenerate MP3 files matching --speaker even if valid files already exist.",
    )
    parser.add_argument(
        "--speaker",
        choices=["all", "mom", "me"],
        default="all",
        help="Which speaker turns to overwrite when --overwrite is set (default: all).",
    )
    parser.add_argument(
        "--concurrency",
        type=int,
        default=4,
        help="Max concurrent Google TTS requests.",
    )
    args = parser.parse_args()
    asyncio.run(
        generate_all(
            overwrite=args.overwrite,
            speaker_filter=args.speaker,
            concurrency=args.concurrency,
        )
    )


if __name__ == "__main__":
    main()
