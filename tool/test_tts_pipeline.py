"""Tests for tool/tts_pipeline.py covering text validation, chunking, MP3 validation,
error handling, retries, and real neural audio generation."""

import asyncio
from pathlib import Path
import tempfile
import unittest

from tts_pipeline import (
    AudioValidationError,
    TextValidationError,
    TtsPipeline,
    count_mpeg_frames,
    join_mp3_chunks,
    validate_and_prepare_text,
    validate_mp3_bytes,
)


def _fake_mp3(frames: int = 4) -> bytes:
    # Minimal valid MPEG-1 Layer III frame headers (0xFF 0xFB 0x90 0x00)
    frame = b"\xff\xfb\x90\x00" + (b"\x00" * 160)
    return b"ID3\x03\x00\x00\x00\x00\x00\x00" + (frame * frames)


class TtsPipelineTests(unittest.TestCase):
    def test_short_sentence_and_punctuation_preserved(self) -> None:
        prep = validate_and_prepare_text("  Where   is the restroom?  ")
        self.assertEqual(prep.normalized_text, "Where is the restroom?")
        self.assertEqual(prep.language, "en")
        self.assertEqual(prep.chunks, ("Where is the restroom?",))

    def test_difficult_vocabulary_and_multilingual_detection(self) -> None:
        prep = validate_and_prepare_text(
            "I want Injera and Doro wat, እባክህ ውሃ ስጠኝ!"
        )
        self.assertEqual(prep.language, "multilingual")
        self.assertIn("Injera", prep.challenging_terms)
        self.assertIn("Doro", prep.challenging_terms)
        self.assertIn("wat", prep.challenging_terms)

    def test_long_paragraph_chunks_at_sentence_boundaries(self) -> None:
        para = " ".join(
            [f"Sentence number {i} is clear and natural." for i in range(1, 25)]
        )
        prep = validate_and_prepare_text(para)
        self.assertGreater(len(prep.chunks), 1)
        for chunk in prep.chunks:
            self.assertLessEqual(len(chunk), 500)
            self.assertTrue(chunk.endswith("."))
        self.assertEqual(" ".join(prep.chunks), prep.normalized_text)

    def test_rejects_empty_and_punctuation_only_text(self) -> None:
        with self.assertRaises(TextValidationError):
            validate_and_prepare_text("   ")
        with self.assertRaises(TextValidationError):
            validate_and_prepare_text("???!!!")

    def test_mp3_validation_rejects_corrupt_and_empty_bytes(self) -> None:
        with self.assertRaises(AudioValidationError):
            validate_mp3_bytes(b"")
        with self.assertRaises(AudioValidationError):
            validate_mp3_bytes(b"not an mp3" * 80)

        good = _fake_mp3(5)
        validate_mp3_bytes(good)
        self.assertGreaterEqual(count_mpeg_frames(good), 4)
        joined = join_mp3_chunks([good, good])
        validate_mp3_bytes(joined)

    def test_retry_recovers_from_transient_failure_and_never_leaves_corrupt_file(self) -> None:
        attempts = {"n": 0}

        async def flaky_synth(text, voice, rate, pitch, volume):
            attempts["n"] += 1
            if attempts["n"] == 1:
                return b"corrupt"
            return _fake_mp3(6)

        async def run():
            with tempfile.TemporaryDirectory() as tmp:
                out = Path(tmp) / "out.mp3"
                pipe = TtsPipeline(synthesizer=flaky_synth, max_retries=3)
                await pipe.generate_to_file("I want water.", out)
                self.assertEqual(attempts["n"], 2)
                validate_mp3_bytes(out.read_bytes())

        asyncio.run(run())

    def test_real_edge_tts_short_long_punctuation_difficult_vocab(self) -> None:
        async def run():
            with tempfile.TemporaryDirectory() as tmp:
                pipe = TtsPipeline()
                cases = {
                    "short.mp3": "I want water.",
                    "punct.mp3": "Where is the restroom? Please help me!",
                    "vocab.mp3": "I want Injera, Shiro, and Doro wat.",
                    "long.mp3": (
                        "Good morning! I am hungry and thirsty. "
                        "Please give me Injera and water first. "
                        "Then I would like to go to the playground."
                    ),
                }
                for name, txt in cases.items():
                    out = Path(tmp) / name
                    await pipe.generate_to_file(txt, out)
                    data = out.read_bytes()
                    validate_mp3_bytes(data)
                    self.assertGreater(count_mpeg_frames(data), 10)

        asyncio.run(run())


if __name__ == "__main__":
    unittest.main(verbosity=2)
