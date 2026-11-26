"""Generates all Afaan Oromoo (Oromo) vocabulary, response, related-form,
sentence-grammar, and priority continuous sentence MP3 clips using Addis AI
(om-leensaa) and writes lib/services/oromo_grammar_audio.dart.

Requires ADDIS_AI_API_KEY environment variable to be set.
"""

from __future__ import annotations

import asyncio
import json
import re
from pathlib import Path

from addis_oromo_tts import AddisInsufficientCreditsError, AddisOromoTtsClient
from tts_pipeline import validate_mp3_bytes

ROOT = Path(__file__).resolve().parent.parent
SEED_PATH = ROOT / "assets" / "seed" / "vocabulary.json"
BUNDLED_AM_PATH = ROOT / "lib" / "services" / "bundled_sentences.dart"
SENTENCES_I18N_PATH = ROOT / "lib" / "services" / "bundled_sentences_i18n.dart"
GRAMMAR_DART_PATH = ROOT / "lib" / "services" / "oromo_grammar_audio.dart"
OUT_DIR = ROOT / "assets" / "audio" / "om"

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


def fnv1a_hex(text: str) -> str:
    h = 0x811C9DC5
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return f"{h:08x}"


def clean_spoken(raw: str) -> str:
    return re.sub(r"\s*\([^)]*\)", "", raw).strip()


def clean_token(raw: str) -> str:
    return re.sub(r"[?.,!()፣]", "", raw).strip()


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


def with_natural_cadence(slug: str, text: str) -> str:
    t = text.strip()
    if not t:
        return t
    if t.endswith((".", "?", "!")):
        return t
    if slug in QUESTION_SLUGS:
        return f"{t}?"
    return f"{t}."


def build_jobs() -> tuple[list[tuple[str, str]], dict[str, str]]:
    seed = json.loads(SEED_PATH.read_text(encoding="utf-8"))
    jobs: list[tuple[str, str]] = []
    seen_slugs: set[str] = set()
    vocab_words: set[str] = set()

    def add_vocab_words(phrase: str) -> None:
        c = clean_spoken(phrase).lower()
        if c:
            vocab_words.add(c)
        for w in c.split():
            t = clean_token(w)
            if t:
                vocab_words.add(t)

    # 1. Core vocabulary items
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            if slug in seen_slugs:
                continue
            om = clean_spoken(it.get("om") or "")
            if om:
                seen_slugs.add(slug)
                jobs.append((slug, with_natural_cadence(slug, om)))
                add_vocab_words(om)

    # 2. Quick-response & emergency items
    responses = [
        ("resp_yes", "Eeyyee"),
        ("resp_no", "Lakki"),
        ("resp_is", "Dha"),
        ("resp_is_not", "Miti"),
        ("resp_ok", "Tole"),
        ("resp_why", "Maaliif"),
        ("pain_shortcut", "Na dhukkube"),
        ("help_me", "Na gargaaraa!"),
    ]
    for slug, txt in responses:
        if slug not in seen_slugs:
            seen_slugs.add(slug)
            jobs.append((slug, txt))
            add_vocab_words(txt)

    # 3. Related conjugated forms
    for cat in seed["categories"]:
        for it in cat["items"]:
            slug = it["slug"]
            for idx, rel in enumerate(it.get("related") or []):
                rel_slug = f"{slug}_rel_{idx}"
                if rel_slug in seen_slugs:
                    continue
                om = clean_spoken(rel.get("om") or "")
                if om:
                    seen_slugs.add(rel_slug)
                    jobs.append((rel_slug, with_natural_cadence(rel_slug, om)))
                    add_vocab_words(om)

    # 4. Extra grammar/sentence tokens
    om_sents = load_dart_map(SENTENCES_I18N_PATH, "kBundledSentenceOm")
    gram_map: dict[str, str] = {}
    for sent in om_sents.values():
        for raw_w in sent.split():
            w = clean_token(raw_w)
            if not w:
                continue
            lower = w.lower()
            if lower not in vocab_words and lower not in gram_map:
                g_slug = f"gram_{fnv1a_hex(lower)}"
                gram_map[lower] = g_slug
                if g_slug not in seen_slugs:
                    seen_slugs.add(g_slug)
                    jobs.append((g_slug, w))

    # 5. Continuous single-clip Oromo sentences (priority starters first, then rest)
    am_audio = load_dart_map(BUNDLED_AM_PATH, "kBundledSentenceAudio")
    ordered_keys = list(PRIORITY_SENTENCE_KEYS) + [
        k for k in am_audio.keys() if k not in PRIORITY_SENTENCE_KEYS
    ]
    for am_key in ordered_keys:
        am_path = am_audio.get(am_key)
        om_text = (om_sents.get(am_key) or "").strip()
        if not am_path or not om_text:
            continue
        stem = Path(am_path).stem
        if stem not in seen_slugs:
            seen_slugs.add(stem)
            jobs.append((stem, om_text))

    return jobs, gram_map


def write_grammar_dart(gram_map: dict[str, str]) -> None:
    lines = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// Generated by tool/generate_oromo_audio.py",
        "",
        "const Map<String, String> kOromoGrammarAudioSlug = {",
    ]
    for k in sorted(gram_map):
        ek = k.replace("'", "\\'")
        lines.append(f"  '{ek}': '{gram_map[k]}',")
    lines.append("};")
    GRAMMAR_DART_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


async def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    jobs, gram_map = build_jobs()
    write_grammar_dart(gram_map)

    client = AddisOromoTtsClient(concurrency=3)
    counters = {"gen": 0, "skip": 0, "fail": 0, "total": len(jobs)}
    print(
        f"Planned Afaan Oromoo clips (words + sentences): {len(jobs)} (voice={client.voice_id}, format={client.output_format})",
        flush=True,
    )

    stop_due_to_credits = False

    async def process_one(slug: str, text: str) -> None:
        nonlocal stop_due_to_credits
        if stop_due_to_credits:
            return
        out_file = OUT_DIR / f"{slug}.mp3"
        if out_file.exists():
            try:
                validate_mp3_bytes(out_file.read_bytes())
                counters["skip"] += 1
                return
            except Exception:
                pass
        try:
            await client.synthesize_to_file(text, out_file, slug_hint=slug)
            counters["gen"] += 1
            done = counters["gen"] + counters["skip"]
            if counters["gen"] % 25 == 0:
                print(
                    f"[{done}/{counters['total']}] gen={counters['gen']} skip={counters['skip']} fail={counters['fail']} credits={client.last_credits_remaining} ETB",
                    flush=True,
                )
        except AddisInsufficientCreditsError as exc:
            if not stop_due_to_credits:
                print(f"Stopped due to credits: {exc}", flush=True)
            stop_due_to_credits = True
        except Exception as exc:
            counters["fail"] += 1
            print(f"FAILED {slug} ({text!r}): {exc}", flush=True)

    await asyncio.gather(*(process_one(s, t) for s, t in jobs))
    print(
        f"Finished Afaan Oromoo: gen={counters['gen']} skip={counters['skip']} fail={counters['fail']} credits={client.last_credits_remaining} ETB",
        flush=True,
    )


if __name__ == "__main__":
    asyncio.run(main())
