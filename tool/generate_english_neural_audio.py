import asyncio
import json
import re
from pathlib import Path

from tts_pipeline import DEFAULT_RATE, DEFAULT_VOICE, TtsPipeline, validate_mp3_bytes

ROOT = Path(__file__).resolve().parent.parent
SEED_PATH = ROOT / "assets" / "seed" / "vocabulary.json"
BUNDLED_AM_PATH = ROOT / "lib" / "services" / "bundled_sentences.dart"
BUNDLED_EN_PATH = ROOT / "lib" / "services" / "bundled_sentences_en.dart"
OUT_DIR = ROOT / "assets" / "audio" / "en"


def clean_spoken(raw: str) -> str:
    s = re.sub(r"\s*\([^)]*\)", "", raw).strip()
    if "/" in s:
        s = s.split("/")[0].strip()
    return s


def load_dart_map(path: Path) -> dict[str, str]:
    text = path.read_text(encoding="utf-8")
    out: dict[str, str] = {}
    for m in re.finditer(r"^\s*'((?:\\'|[^'])*)':\s*'((?:\\'|[^'])*)',", text, re.M):
        k = m.group(1).replace("\\'", "'")
        v = m.group(2).replace("\\'", "'")
        out[k] = v
    return out


def build_jobs() -> list[tuple[str, str]]:
    seed = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    jobs: list[tuple[str, str]] = []
    seen_slugs: set[str] = set()

    # 1. Vocabulary items
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            if slug in seen_slugs:
                continue
            seen_slugs.add(slug)
            en = clean_spoken(it.get("en") or "")
            if en:
                jobs.append((slug, en))

    # 2. Quick-response & emergency items
    responses = [
        ("resp_yes", "Yes"),
        ("resp_no", "No"),
        ("resp_is", "Is"),
        ("resp_is_not", "Is not"),
        ("resp_ok", "OK"),
        ("resp_why", "Why"),
        ("pain_shortcut", "I am in pain"),
        ("help_me", "Help me!"),
    ]
    for slug, text in responses:
        if slug not in seen_slugs:
            seen_slugs.add(slug)
            jobs.append((slug, text))

    # 3. Related forms
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            for idx, rel in enumerate(it.get("related") or []):
                rel_slug = f"{slug}_rel_{idx}"
                if rel_slug in seen_slugs:
                    continue
                en = clean_spoken(rel.get("en") or "")
                if en:
                    seen_slugs.add(rel_slug)
                    jobs.append((rel_slug, en))

    # 4. Bundled English sentences (821)
    am_audio = load_dart_map(BUNDLED_AM_PATH)
    en_sents = load_dart_map(BUNDLED_EN_PATH)
    for am_text, am_path in am_audio.items():
        en_text = en_sents.get(am_text, "").strip()
        if not en_text:
            continue
        stem = Path(am_path).stem
        if stem not in seen_slugs:
            seen_slugs.add(stem)
            jobs.append((stem, en_text))

    return jobs


async def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    jobs = build_jobs()
    pipeline = TtsPipeline(voice=DEFAULT_VOICE, rate=DEFAULT_RATE, concurrency=6)
    counters = {"gen": 0, "skip": 0, "fail": 0, "total": len(jobs)}

    print(
        f"Planned English neural MP3 clips: {len(jobs)} (voice={DEFAULT_VOICE}, rate={DEFAULT_RATE})",
        flush=True,
    )

    async def process(slug: str, text: str) -> None:
        out_file = OUT_DIR / f"{slug}.mp3"
        if out_file.exists():
            try:
                validate_mp3_bytes(out_file.read_bytes())
                counters["skip"] += 1
                return
            except Exception:
                pass
        try:
            await pipeline.generate_to_file(text, out_file)
            counters["gen"] += 1
            done = counters["gen"] + counters["skip"]
            if counters["gen"] % 50 == 0:
                print(
                    f"[{done}/{counters['total']}] gen={counters['gen']} skip={counters['skip']} fail={counters['fail']}",
                    flush=True,
                )
        except Exception as e:
            counters["fail"] += 1
            print(f"FAILED {slug} ({text!r}): {e}", flush=True)

    await asyncio.gather(*(process(s, t) for s, t in jobs))
    print(
        f"Done! gen={counters['gen']} skip={counters['skip']} fail={counters['fail']} total={counters['total']}",
        flush=True,
    )


if __name__ == "__main__":
    asyncio.run(main())
