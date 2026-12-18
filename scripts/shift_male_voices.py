#!/usr/bin/env python3
"""Make `<slug>_male.mp3` next to each female Amharic / English clip.

No keys and no network: the existing female clip is converted with Praat's
"Change gender" (lower pitch and formants). Needs `pip install praat-parselmouth`
and ffmpeg on PATH.

  python scripts/shift_male_voices.py --lang am --limit 5   # sample
  python scripts/shift_male_voices.py --lang am
  python scripts/shift_male_voices.py --lang en
"""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import parselmouth
from parselmouth.praat import call

ROOT = Path(__file__).resolve().parent.parent
FORMANT_RATIO = 0.86
MEDIAN_F0_HZ = 115.0
PITCH_RANGE = 1.0
DURATION = 1.03


def shift(src: Path, dst: Path) -> None:
    with tempfile.TemporaryDirectory() as t:
        t = Path(t)
        wav, out = t / "in.wav", t / "out.wav"
        subprocess.run(["ffmpeg", "-y", "-i", str(src), "-ar", "24000", "-ac", "1", str(wav)],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        snd = parselmouth.Sound(str(wav))
        res = call(snd, "Change gender", 75.0, 400.0, FORMANT_RATIO, MEDIAN_F0_HZ, PITCH_RANGE, DURATION)
        res.save(str(out), "WAV")
        tmp = dst.with_suffix(".tmp.mp3")
        subprocess.run(["ffmpeg", "-y", "-i", str(out), "-ar", "24000", "-ac", "1", "-b:a", "64k", str(tmp)],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        tmp.replace(dst)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", required=True, choices=["am", "en"])
    ap.add_argument("--limit", type=int, default=0)
    a = ap.parse_args()
    folder = ROOT / "assets" / "audio" / a.lang
    done = 0
    for src in sorted(folder.glob("*.mp3")):
        if src.stem.endswith("_male"):
            continue
        dst = src.with_name(f"{src.stem}_male.mp3")
        if dst.exists():
            continue
        try:
            shift(src, dst)
        except Exception as e:  # keep going; report at the end
            print("FAILED", src.name, e, file=sys.stderr)
            continue
        done += 1
        if a.limit and done >= a.limit:
            break
    print(f"made {done} male clips in {folder}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
