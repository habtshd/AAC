"""Tests for Addis AI Afaan Oromoo TTS module (unit + optional live API tests)."""

import asyncio
import os
from pathlib import Path
import tempfile
import unittest

from addis_oromo_tts import (
    AddisApiKeyMissingError,
    AddisOromoTtsClient,
    get_addis_api_key,
    prepare_oromo_text,
)
from tts_pipeline import TextValidationError, count_mpeg_frames, validate_mp3_bytes


class AddisOromoTtsTests(unittest.TestCase):
    def test_requires_env_var_without_hardcoding(self) -> None:
        prev = os.environ.pop("ADDIS_AI_API_KEY", None)
        try:
            with self.assertRaises(AddisApiKeyMissingError):
                get_addis_api_key()
        finally:
            if prev is not None:
                os.environ["ADDIS_AI_API_KEY"] = prev

    def test_preserves_qubee_orthography_and_punctuation(self) -> None:
        prep = prepare_oromo_text("  Baay'ee   galatoomi!  Mana qulqullinaa eessa dha? ")
        self.assertEqual(
            prep.normalized_text,
            "Baay'ee galatoomi! Mana qulqullinaa eessa dha?",
        )
        self.assertIn("Baay'ee", prep.vocabulary)
        self.assertIn("qulqullinaa", prep.vocabulary)

    def test_long_oromo_paragraph_chunks_at_sentence_boundaries(self) -> None:
        para = " ".join(
            [
                "Akkam jirta? Ani nagaa koo dha, galatoomi.",
                "Dheebodheera, bishaan dhuguu nan barbaada.",
                "Beela'eera, buddeena nyaachuu nan barbaada.",
                "Dadhabbeera, rafuu nan barbaada.",
                "Maaloo na gargaari, mana qulqullinaa eessa dha?",
                "Kottaa gara mana barumsaa deemna.",
                "Killee affeelamaa fi shiroo nan jaalladha.",
                "Boru wal argina, nagaan turi!",
            ]
            * 2
        )
        prep = prepare_oromo_text(para)
        self.assertGreater(len(prep.chunks), 1)
        self.assertEqual(" ".join(prep.chunks), prep.normalized_text)

    def test_rejects_empty_or_non_speakable_text(self) -> None:
        with self.assertRaises(TextValidationError):
            prepare_oromo_text("   ")
        with self.assertRaises(TextValidationError):
            prepare_oromo_text("?!!")

    @unittest.skipUnless(
        bool(os.environ.get("ADDIS_AI_API_KEY", "").strip()),
        "ADDIS_AI_API_KEY not set",
    )
    def test_live_addis_ai_oromo_short_long_punctuation_and_difficult_vocab(self) -> None:
        async def run() -> None:
            client = AddisOromoTtsClient(voice_id="om-leensaa")
            cases = {
                "short.mp3": "Bishaan nan barbaada.",
                "punct.mp3": "Mana qulqullinaa eessa dha? Maaloo na gargaari!",
                "qubee.mp3": "Killee affeelamaa, dheebodheera, baay'ee galatoomi!",
                "long.mp3": (
                    "Nagaa, akkam jirta? Ani nagaa koo dha. "
                    "Dheebodheera, bishaan dhuguu nan barbaada. "
                    "Beela'eera, buddeena nyaachuu nan barbaada. "
                    "Boru wal argina, nagaan turi!"
                ),
            }
            with tempfile.TemporaryDirectory() as tmp:
                for fname, text in cases.items():
                    out = Path(tmp) / fname
                    await client.synthesize_to_file(
                        text, out, overwrite=True, slug_hint=fname
                    )
                    data = out.read_bytes()
                    validate_mp3_bytes(data)
                    self.assertGreater(count_mpeg_frames(data), 5)

        asyncio.run(run())


if __name__ == "__main__":
    unittest.main(verbosity=2)
