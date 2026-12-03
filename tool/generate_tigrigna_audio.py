"""Generates all Tigrigna (ti) vocabulary, response, related-form,
sentence-grammar, and priority continuous sentence MP3 clips using Addis AI
(language="ti", voice_id="ti-freweyni") and writes
lib/services/tigrigna_grammar_audio.dart.

Requires ADDIS_AI_API_KEY environment variable to be set.
Tracks completed clips in tool/.tigrigna_voice_manifest.json so legacy
robotic clips (e.g. Hasab AI) are automatically replaced with ti-freweyni
without re-generating clips already synthesized with ti-freweyni.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import re
from pathlib import Path

from addis_oromo_tts import AddisInsufficientCreditsError
from addis_tigrigna_tts import AddisTigrignaTtsClient, DEFAULT_TIGRIGNA_VOICE
from tts_pipeline import validate_mp3_bytes

ROOT = Path(__file__).resolve().parent.parent
SEED_PATH = ROOT / "assets" / "seed" / "vocabulary.json"
BUNDLED_AM_PATH = ROOT / "lib" / "services" / "bundled_sentences.dart"
SENTENCES_I18N_PATH = ROOT / "lib" / "services" / "bundled_sentences_i18n.dart"
GRAMMAR_DART_PATH = ROOT / "lib" / "services" / "tigrigna_grammar_audio.dart"
OUT_DIR = ROOT / "assets" / "audio" / "ti"
MANIFEST_PATH = Path(__file__).resolve().parent / ".tigrigna_voice_manifest.json"

PRIORITY_SENTENCE_KEYS = [
    "ውሃ እፈልጋለሁ",
    "እንጀራ መብላት እፈልጋለሁ",
    "ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ",
    "እባክህ እርዳኝ",
    "ደህና ነኝ አመሰግናለሁ",
    "ውሃ እና እንጀራ እፈልጋለሁ",
    "ወተት መጠጣት እፈልጋለሁ",
    "ዳቦ እፈልጋለሁ",
    "ወደ ቤት መሄድ እፈልጋለሁ",
    "ወደ ትምህርት ቤት መሄድ እፈልጋለሁ",
    "ወደ ሆስፒታል መሄድ እፈልጋለሁ",
    "ራበኝ እንጀራ መብላት እፈልጋለሁ",
    "ጠማኝ ውሃ እፈልጋለሁ",
    "ደከመኝ መተኛት እፈልጋለሁ",
    "በጣም ደስ አለኝ",
    "ራሴን አመመኝ",
    "ሆዴን አመመኝ",
    "ትኩሳት አለኝ",
    "ህመም አለኝ",
    "እናቴን እፈልጋለሁ",
    "አባቴን እፈልጋለሁ",
    "ወንድሜን እፈልጋለሁ",
    "እህቴን እፈልጋለሁ",
    "ሰላም ደህና ነህ",
    "በጣም አመሰግናለሁ",
    "አመሰግናለሁ ደህና ሁን",
    "መጸዳጃ ቤት የት ነው",
    "ቤት የት ነው",
    "የት ነው",
    "የት እንሂድ",
    "ምን ነው",
    "ማን ነው",
    "እንዴት ነህ",
]

QUESTION_SLUGS = {
    "what",
    "who",
    "where",
    "when",
    "why",
    "how",
    "are_you_fine",
    "how_are_you",
    "how_are_you_f",
}


def fnv1a_hex(text: str) -> str:
    h = 0x811C9DC5
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return f"{h:08x}"


def clean_spoken(raw: str) -> str:
    return re.sub(r"\s*\([^)]*\)", "", raw).strip()


def clean_token(raw: str) -> str:
    return re.sub(r"[?.,!()፣።፤፥፧]", "", raw).strip()


def normalize_ti(raw: str) -> str:
    return (
        raw.replace("ሓ", "ሃ")
        .replace("ሐ", "ሀ")
        .replace("ሑ", "ሁ")
        .replace("ሒ", "ሂ")
        .replace("ሔ", "ሄ")
        .replace("ሕ", "ህ")
        .replace("ሖ", "ሆ")
    )


def with_natural_cadence(slug: str, text: str) -> str:
    t = text.strip()
    if not t:
        return t
    if t.endswith((".", "?", "!", "።", "፧")):
        return t
    if slug in QUESTION_SLUGS:
        return f"{t}?"
    return f"{t}።"


def load_dart_map(path: Path, map_name: str | None = None) -> dict[str, str]:
    text = path.read_text(encoding="utf-8")
    if map_name:
        m = re.search(
            rf"const Map<String, String> {re.escape(map_name)} = \{{(.*?)\}};",
            text,
            re.S,
        )
        if not m:
            raise RuntimeError(f"Could not find {map_name}")
        text = m.group(1)
    out: dict[str, str] = {}
    for hit in re.finditer(
        r"^\s*'((?:\\'|[^'])*)':\s*'((?:\\'|[^'])*)',", text, re.M
    ):
        k = hit.group(1).replace("\\'", "'")
        v = hit.group(2).replace("\\'", "'")
        out[k] = v
    return out


def build_jobs(scope: str = "all") -> tuple[list[tuple[str, str]], dict[str, str]]:
    if scope not in ("core", "priority", "all"):
        raise ValueError(f"Invalid scope {scope!r}; expected 'core', 'priority', or 'all'.")

    seed = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    jobs: list[tuple[str, str]] = []
    seen_slugs: set[str] = set()
    vocab_words: set[str] = set()

    def add_vocab_words(phrase: str) -> None:
        c = clean_spoken(phrase).lower()
        if c:
            vocab_words.add(normalize_ti(c))
        for w in c.split():
            t = clean_token(w)
            if t:
                vocab_words.add(normalize_ti(t))

    # 1. Core vocabulary items
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            if slug in seen_slugs:
                continue
            ti = clean_spoken(it.get("ti") or "")
            if ti:
                seen_slugs.add(slug)
                jobs.append((slug, with_natural_cadence(slug, ti)))
                add_vocab_words(ti)

    # 2. Quick-response & emergency items
    responses = [
        ("resp_yes", "እወ።"),
        ("resp_no", "ኣይፋል።"),
        ("resp_is", "እዩ።"),
        ("resp_is_not", "ኣይኮነን።"),
        ("resp_ok", "ሕራይ።"),
        ("resp_why", "ስለምንታይ?"),
        ("pain_shortcut", "ኣሕሚሙኒ።"),
        ("help_me", "ሓግዙኒ!"),
    ]
    for slug, txt in responses:
        if slug not in seen_slugs:
            seen_slugs.add(slug)
            jobs.append((slug, txt))
            add_vocab_words(txt)

    if scope == "core":
        return jobs, {}

    ti_sents = load_dart_map(SENTENCES_I18N_PATH, "kBundledSentenceTi")
    am_audio = load_dart_map(BUNDLED_AM_PATH, "kBundledSentenceAudio")

    if scope == "priority":
        for am_key in PRIORITY_SENTENCE_KEYS:
            am_path = am_audio.get(am_key)
            ti_text = (ti_sents.get(am_key) or "").strip()
            if not am_path or not ti_text:
                continue
            stem = Path(am_path).stem
            if stem not in seen_slugs:
                seen_slugs.add(stem)
                jobs.append((stem, with_natural_cadence(stem, ti_text)))
        return jobs, {}

    # 3. Related conjugated forms (scope == "all")
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            for idx, rel in enumerate(it.get("related") or []):
                rel_slug = f"{slug}_rel_{idx}"
                if rel_slug in seen_slugs:
                    continue
                ti = clean_spoken(rel.get("ti") or "")
                if ti:
                    seen_slugs.add(rel_slug)
                    jobs.append((rel_slug, with_natural_cadence(rel_slug, ti)))
                    add_vocab_words(ti)

    # 4. Extra grammar/sentence tokens (scope == "all")
    gram_map: dict[str, str] = {}
    for sent in ti_sents.values():
        for raw_w in sent.split():
            w = clean_token(raw_w)
            if not w:
                continue
            norm = normalize_ti(w.lower())
            if norm not in vocab_words and norm not in gram_map:
                g_slug = f"gram_{fnv1a_hex(norm)}"
                gram_map[norm] = g_slug
                if g_slug not in seen_slugs:
                    seen_slugs.add(g_slug)
                    jobs.append((g_slug, f"{w}።"))

    # 5. Continuous single-clip Tigrigna sentences (priority starters first, then rest)
    ordered_keys = list(PRIORITY_SENTENCE_KEYS) + [
        k for k in am_audio.keys() if k not in PRIORITY_SENTENCE_KEYS
    ]
    for am_key in ordered_keys:
        am_path = am_audio.get(am_key)
        ti_text = (ti_sents.get(am_key) or "").strip()
        if not am_path or not ti_text:
            continue
        stem = Path(am_path).stem
        if stem not in seen_slugs:
            seen_slugs.add(stem)
            jobs.append((stem, with_natural_cadence(stem, ti_text)))

    return jobs, gram_map


def write_grammar_dart(gram_map: dict[str, str]) -> None:
    lines = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// Generated by tool/generate_tigrigna_audio.py",
        "",
        "const Map<String, String> kTigrignaGrammarAudioSlug = {",
    ]
    for k in sorted(gram_map):
        ek = k.replace("'", "\\'")
        lines.append(f"  '{ek}': '{gram_map[k]}',")
    lines.append("};")
    GRAMMAR_DART_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def load_manifest(path: Path) -> dict[str, str]:
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return {str(k): str(v) for k, v in data.items()} if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_manifest(path: Path, manifest: dict[str, str]) -> None:
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    tmp.replace(path)


def _is_valid_migrated(out_file: Path, slug: str, manifest: dict[str, str], voice_id: str) -> bool:
    if manifest.get(slug) != voice_id or not out_file.exists():
        return False
    try:
        validate_mp3_bytes(out_file.read_bytes())
        return True
    except Exception:
        return False


async def run_generation(
    *,
    voice_id: str = DEFAULT_TIGRIGNA_VOICE,
    scope: str = "core",
    limit: int | None = None,
    overwrite: bool = False,
    dry_run: bool = False,
    concurrency: int = 1,
    out_dir: Path = OUT_DIR,
    manifest_path: Path = MANIFEST_PATH,
    client: AddisTigrignaTtsClient | None = None,
) -> dict[str, int]:
    out_dir.mkdir(parents=True, exist_ok=True)
    jobs, gram_map = build_jobs(scope=scope)
    if scope == "all":
        write_grammar_dart(gram_map)

    manifest = load_manifest(manifest_path)

    # Seed text->file cache from any already-migrated clips for zero-cost local reuse
    text_to_file: dict[str, Path] = {}
    if not overwrite:
        for slug, text in jobs:
            out_file = out_dir / f"{slug}.mp3"
            if _is_valid_migrated(out_file, slug, manifest, voice_id):
                text_to_file.setdefault(text, out_file)

    # Partition jobs into skip, free local copies, and unique paid API calls
    pending_unique: list[tuple[str, str]] = []
    pending_dupes: list[tuple[str, str]] = []
    seen_pending_texts: set[str] = set()
    skip_count = 0

    for slug, text in jobs:
        out_file = out_dir / f"{slug}.mp3"
        if not overwrite and _is_valid_migrated(out_file, slug, manifest, voice_id):
            skip_count += 1
            continue
        if not overwrite and text in text_to_file:
            pending_dupes.append((slug, text))
        elif text in seen_pending_texts:
            pending_dupes.append((slug, text))
        else:
            seen_pending_texts.add(text)
            pending_unique.append((slug, text))

    effective_unique = pending_unique[:limit] if limit is not None else pending_unique
    total_chars = sum(len(t) for _, t in effective_unique)

    counters = {
        "gen": 0,
        "copied": 0,
        "skip": skip_count,
        "fail": 0,
        "api_planned": len(effective_unique),
        "dupes_saved": len(pending_dupes),
        "chars_planned": total_chars,
        "total": len(jobs),
    }

    print(
        f"Plan [scope={scope}, voice={voice_id}]: total={len(jobs)} | "
        f"skip={skip_count} | api_calls={len(effective_unique)} ({total_chars} chars) | "
        f"free_dupes={len(pending_dupes)}",
        flush=True,
    )

    if dry_run or (not effective_unique and not pending_dupes):
        return counters

    tts_client = client or AddisTigrignaTtsClient(
        voice_id=voice_id, concurrency=max(1, concurrency)
    )
    stop_due_to_credits = False
    state_lock = asyncio.Lock()

    async def process_unique(slug: str, text: str) -> None:
        nonlocal stop_due_to_credits
        if stop_due_to_credits:
            return
        out_file = out_dir / f"{slug}.mp3"
        try:
            await tts_client.synthesize_to_file(
                text, out_file, overwrite=True, slug_hint=slug
            )
            async with state_lock:
                text_to_file[text] = out_file
                manifest[slug] = tts_client.voice_id
                save_manifest(manifest_path, manifest)
                counters["gen"] += 1
                if counters["gen"] % 10 == 0 or counters["gen"] == len(effective_unique):
                    credits_info = (
                        f" | credits_left={tts_client.last_credits_remaining}"
                        if tts_client.last_credits_remaining is not None
                        else ""
                    )
                    print(
                        f"[{counters['gen']}/{len(effective_unique)}] gen={counters['gen']} fail={counters['fail']}{credits_info}",
                        flush=True,
                    )
        except AddisInsufficientCreditsError as exc:
            if not stop_due_to_credits:
                print(f"Stopped due to credits: {exc}", flush=True)
            stop_due_to_credits = True
        except Exception as exc:
            counters["fail"] += 1
            print(f"FAILED {slug} ({text!r}): {exc}", flush=True)

    try:
        await asyncio.gather(*(process_unique(s, t) for s, t in effective_unique))

        # Copy duplicate texts locally at zero API cost
        for slug, text in pending_dupes:
            src = text_to_file.get(text)
            if src is None or not src.exists():
                continue
            dest = out_dir / f"{slug}.mp3"
            tmp = dest.with_suffix(".mp3.tmp")
            tmp.write_bytes(src.read_bytes())
            tmp.replace(dest)
            manifest[slug] = tts_client.voice_id
            counters["copied"] += 1
    finally:
        save_manifest(manifest_path, manifest)

    print(
        f"Finished Tigrigna ({tts_client.voice_id}): gen={counters['gen']} "
        f"copied={counters['copied']} skip={counters['skip']} fail={counters['fail']}",
        flush=True,
    )
    return counters


def main() -> None:
    parser = argparse.ArgumentParser(description="Cost-safe Tigrigna AAC audio generator via Addis AI.")
    parser.add_argument("--voice", default=DEFAULT_TIGRIGNA_VOICE, help="Addis AI Tigrinya voice ID")
    parser.add_argument("--scope", choices=("core", "priority", "all"), default="core", help="Subset of clips to generate (default: core)")
    parser.add_argument("--limit", type=int, default=None, help="Max paid API calls for this run")
    parser.add_argument("--concurrency", type=int, default=1, help="Concurrent API requests (default: 1)")
    parser.add_argument("--overwrite", action="store_true", help="Regenerate even if manifest already records this voice")
    parser.add_argument("--dry-run", action="store_true", help="Print exact API call and character count without spending credits")
    args = parser.parse_args()
    asyncio.run(
        run_generation(
            voice_id=args.voice,
            scope=args.scope,
            limit=args.limit,
            overwrite=args.overwrite,
            dry_run=args.dry_run,
            concurrency=args.concurrency,
        )
    )


if __name__ == "__main__":
    main()
