#!/usr/bin/env python3
"""Prepare downloadable PRO voice packs for both APK and Web.

Amharic female (`audio/am/*.mp3` without `_male`) stays bundled in the app for
the free tier. The remaining 7 packs are copied into `build/voice_packs/<packId>/`
with per-pack and root JSON manifests containing SHA-256 hashes and sizes, ready
to upload to the object storage bucket under `voice_packs/`.

Packs:
  am_male    en_female   en_male
  om_female  om_male
  ti_female  ti_male

Usage:
  python scripts/build_voice_packs.py              # writes to build/voice_packs/
  python scripts/build_voice_packs.py --out <dir>  # custom output dir
  python scripts/build_voice_packs.py --manifest-only  # manifests only (no copy)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIO_ROOT = ROOT / "assets" / "audio"
DEFAULT_OUT = ROOT / "build" / "voice_packs"

PACK_DEFS = [
    ("am_male", "am", "male", "Amharic Male"),
    ("en_female", "en", "female", "English Female"),
    ("en_male", "en", "male", "English Male"),
    ("om_female", "om", "female", "Afaan Oromoo Female"),
    ("om_male", "om", "male", "Afaan Oromoo Male"),
    ("ti_female", "ti", "female", "Tigrinya Female"),
    ("ti_male", "ti", "male", "Tigrinya Male"),
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_packs(out_dir: Path, manifest_only: bool = False, version: str = "1") -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    summary_packs = []

    for pack_id, lang, gender, label in PACK_DEFS:
        src_dir = AUDIO_ROOT / ("am_male" if pack_id == "am_male" else lang)
        if not src_dir.exists():
            continue
        files = sorted(
            f for f in src_dir.glob("*.mp3")
            if (f.name.endswith("_male.mp3") if gender == "male" else not f.name.endswith("_male.mp3"))
        )
        pack_dir = out_dir / pack_id
        if not manifest_only:
            pack_dir.mkdir(parents=True, exist_ok=True)

        entries = []
        total_bytes = 0
        for f in files:
            size = f.stat().st_size
            total_bytes += size
            digest = sha256_file(f)
            entries.append({"name": f.name, "size": size, "sha256": digest})
            if not manifest_only:
                dst = pack_dir / f.name
                if not dst.exists() or dst.stat().st_size != size:
                    shutil.copy2(f, dst)

        pack_manifest = {
            "id": pack_id,
            "lang": lang,
            "gender": gender,
            "label": label,
            "version": version,
            "fileCount": len(entries),
            "totalBytes": total_bytes,
            "files": entries,
        }
        pack_manifest_path = out_dir / f"{pack_id}.manifest.json"
        pack_manifest_path.write_text(
            json.dumps(pack_manifest, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        summary_packs.append({
            "id": pack_id,
            "lang": lang,
            "gender": gender,
            "label": label,
            "version": version,
            "fileCount": len(entries),
            "totalBytes": total_bytes,
        })
        print(f"  {pack_id:10s}: {len(entries):4d} files | {total_bytes / 1e6:5.1f} MB")

    root_manifest = {"version": version, "packs": summary_packs}
    (out_dir / "manifest.json").write_text(
        json.dumps(root_manifest, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    total_mb = sum(p["totalBytes"] for p in summary_packs) / 1e6
    print(f"Total downloadable packs: {len(summary_packs)} ({total_mb:.1f} MB) -> {out_dir}")
    return root_manifest


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT, help="output directory")
    ap.add_argument("--version", default="1", help="manifest version string")
    ap.add_argument("--manifest-only", action="store_true", help="only write JSON manifests, do not copy MP3s")
    args = ap.parse_args()
    build_packs(args.out, manifest_only=args.manifest_only, version=args.version)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
