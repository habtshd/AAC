"""Tests for Addis AI Tigrinya (ti-freweyni) TTS module and generator."""

import asyncio
import base64
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import urllib.error
from unittest.mock import patch

from addis_oromo_tts import AddisApiKeyMissingError
from addis_tigrigna_tts import (
    DEFAULT_TIGRIGNA_VOICE,
    AddisNonRetryableError,
    AddisTigrignaTtsClient,
    find_optional_ffmpeg,
    prepare_tigrigna_text,
    verify_clean_audio_bytes,
)
import generate_tigrigna_audio
from tts_pipeline import AudioValidationError, TextValidationError, validate_mp3_bytes


def _fake_mp3(frames: int = 4) -> bytes:
    frame = b"\xff\xfb\x90\x00" + (b"\x00" * 160)
    return b"ID3\x03\x00\x00\x00\x00\x00\x00" + (frame * frames)


class _FakeHttpResponse:
    def __init__(self, payload: dict) -> None:
        self._body = json.dumps(payload).encode("utf-8")

    def read(self) -> bytes:
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return False


class AddisTigrignaTtsTests(unittest.TestCase):
    def test_default_voice_is_freweyni(self) -> None:
        self.assertEqual(DEFAULT_TIGRIGNA_VOICE, "ti-freweyni")

    def test_requires_env_var_without_hardcoding(self) -> None:
        prev = os.environ.pop("ADDIS_AI_API_KEY", None)
        try:
            with self.assertRaises(AddisApiKeyMissingError):
                AddisTigrignaTtsClient()
        finally:
            if prev is not None:
                os.environ["ADDIS_AI_API_KEY"] = prev

    def test_rejects_unsupported_voice(self) -> None:
        with self.assertRaises(ValueError):
            AddisTigrignaTtsClient(api_key="test_key", voice_id="ti-nonexistent")

    def test_preserves_geez_text_and_rejects_empty(self) -> None:
        prep = prepare_tigrigna_text("  ሰላም፡   ከመይ ኣለኻ?  ማይ ይደሊ ኣለኹ። ")
        self.assertEqual(prep.normalized_text, "ሰላም፡ ከመይ ኣለኻ? ማይ ይደሊ ኣለኹ።")
        self.assertGreaterEqual(len(prep.vocabulary), 4)

        with self.assertRaises(TextValidationError):
            prepare_tigrigna_text("   ")
        with self.assertRaises(TextValidationError):
            prepare_tigrigna_text("።?!?")

    def test_client_requests_ti_freweyni_and_writes_mp3(self) -> None:
        captured: list[dict] = []
        mp3_bytes = _fake_mp3(6)
        b64 = base64.b64encode(mp3_bytes).decode("ascii")

        def fake_urlopen(req, timeout=45.0):
            captured.append(json.loads(req.data.decode("utf-8")))
            return _FakeHttpResponse(
                {
                    "data": {
                        "audio": f"data:audio/mpeg;base64,{b64}",
                        "usage": {"credits_remaining": 42.5},
                    }
                }
            )

        async def run() -> None:
            client = AddisTigrignaTtsClient(api_key="test_key")
            with tempfile.TemporaryDirectory() as tmp:
                out = Path(tmp) / "water.mp3"
                with (
                    patch("addis_tigrigna_tts.urllib.request.urlopen", side_effect=fake_urlopen),
                    patch("addis_tigrigna_tts.find_optional_ffmpeg", return_value=None),
                ):
                    await client.synthesize_to_file("ማይ።", out, slug_hint="water")
                validate_mp3_bytes(out.read_bytes())
                self.assertEqual(client.last_credits_remaining, 42.5)

        asyncio.run(run())
        self.assertEqual(len(captured), 1)
        self.assertEqual(captured[0]["language"], "ti")
        self.assertEqual(captured[0]["voice_id"], "ti-freweyni")
        self.assertEqual(captured[0]["text"], "ማይ።")

    def test_manifest_replaces_legacy_clips_and_skips_freweyni(self) -> None:
        mp3_bytes = _fake_mp3(5)
        b64 = base64.b64encode(mp3_bytes).decode("ascii")

        def fake_urlopen(req, timeout=45.0):
            return _FakeHttpResponse(
                {"data": {"audio": f"data:audio/mpeg;base64,{b64}"}}
            )

        async def run() -> None:
            with tempfile.TemporaryDirectory() as tmp:
                tmp_path = Path(tmp)
                out_dir = tmp_path / "ti"
                out_dir.mkdir()
                manifest_path = tmp_path / ".manifest.json"
                grammar_path = tmp_path / "grammar.dart"

                # Simulate one already-migrated freweyni clip and one legacy Hasab clip
                (out_dir / "already_freweyni.mp3").write_bytes(mp3_bytes)
                (out_dir / "legacy_hasab.mp3").write_bytes(mp3_bytes)
                manifest_path.write_text(
                    json.dumps({"already_freweyni": "ti-freweyni"}),
                    encoding="utf-8",
                )

                fake_jobs = [
                    ("already_freweyni", "እወ።"),
                    ("legacy_hasab", "ማይ።"),
                ]

                client = AddisTigrignaTtsClient(api_key="test_key", concurrency=2)
                with (
                    patch.object(generate_tigrigna_audio, "GRAMMAR_DART_PATH", grammar_path),
                    patch.object(generate_tigrigna_audio, "build_jobs", return_value=(fake_jobs, {})),
                    patch("addis_tigrigna_tts.urllib.request.urlopen", side_effect=fake_urlopen),
                    patch("addis_tigrigna_tts.find_optional_ffmpeg", return_value=None),
                ):
                    counters = await generate_tigrigna_audio.run_generation(
                        out_dir=out_dir,
                        manifest_path=manifest_path,
                        client=client,
                    )

                self.assertEqual(counters["skip"], 1)
                self.assertEqual(counters["gen"], 1)
                self.assertEqual(counters["fail"], 0)
                saved = json.loads(manifest_path.read_text(encoding="utf-8"))
                self.assertEqual(saved["legacy_hasab"], "ti-freweyni")

        asyncio.run(run())

    def test_dedup_limit_dry_run_and_no_retry_on_400(self) -> None:
        mp3_bytes = _fake_mp3(5)
        b64 = base64.b64encode(mp3_bytes).decode("ascii")
        api_calls: list[str] = []

        def fake_urlopen(req, timeout=45.0):
            payload = json.loads(req.data.decode("utf-8"))
            api_calls.append(payload["text"])
            return _FakeHttpResponse(
                {"data": {"audio": f"data:audio/mpeg;base64,{b64}"}}
            )

        async def run() -> None:
            with tempfile.TemporaryDirectory() as tmp:
                tmp_path = Path(tmp)
                out_dir = tmp_path / "ti"
                manifest_path = tmp_path / ".manifest.json"
                fake_jobs = [
                    ("word_a", "ማይ።"),
                    ("word_a_dup", "ማይ።"),
                    ("word_b", "እወ።"),
                    ("word_c", "ኣይፋል።"),
                ]

                client = AddisTigrignaTtsClient(api_key="test_key", concurrency=1)
                with (
                    patch.object(generate_tigrigna_audio, "build_jobs", return_value=(fake_jobs, {})),
                    patch("addis_tigrigna_tts.urllib.request.urlopen", side_effect=fake_urlopen),
                    patch("addis_tigrigna_tts.find_optional_ffmpeg", return_value=None),
                ):
                    dry = await generate_tigrigna_audio.run_generation(
                        dry_run=True,
                        out_dir=out_dir,
                        manifest_path=manifest_path,
                        client=client,
                    )
                    self.assertEqual(len(api_calls), 0)
                    self.assertEqual(dry["api_planned"], 3)
                    self.assertEqual(dry["dupes_saved"], 1)

                    capped = await generate_tigrigna_audio.run_generation(
                        limit=2,
                        out_dir=out_dir,
                        manifest_path=manifest_path,
                        client=client,
                    )
                    self.assertEqual(len(api_calls), 2)
                    self.assertEqual(capped["gen"], 2)
                    self.assertEqual(capped["copied"], 1)
                    validate_mp3_bytes((out_dir / "word_a_dup.mp3").read_bytes())

                # Non-retryable 400 should only call urlopen once (no retries)
                bad_calls = {"n": 0}

                def fake_400(req, timeout=45.0):
                    bad_calls["n"] += 1
                    raise urllib.error.HTTPError(
                        req.full_url, 400, "Bad Request", {}, io.BytesIO(b'{"error":"bad"}')
                    )

                with patch("addis_tigrigna_tts.urllib.request.urlopen", side_effect=fake_400):
                    with self.assertRaises(AddisNonRetryableError):
                        await client.synthesize_to_file("ማይ።", out_dir / "bad.mp3")
                self.assertEqual(bad_calls["n"], 1)

        asyncio.run(run())

    def test_verify_clean_audio_accepts_freweyni_and_rejects_silence(self) -> None:
        ffmpeg = find_optional_ffmpeg()
        if not ffmpeg:
            self.skipTest("ffmpeg not installed")

        sample = Path(
            r"C:\Users\habts\Downloads\AAc\scratch\tigrigna_voice_samples\1_ti-freweyni_calm_female.mp3"
        )
        if sample.is_file():
            verify_clean_audio_bytes(sample.read_bytes(), "ሰላም፡ ከመይ ኣለኻ? ማይ ክሰቲ ይደሊ ኣለኹ።")

        # Synthesize 1.0s of pure silence via ffmpeg and ensure validator rejects it
        proc = subprocess.run(
            [
                ffmpeg,
                "-hide_banner",
                "-loglevel",
                "error",
                "-f",
                "lavfi",
                "-i",
                "anullsrc=r=44100:cl=mono",
                "-t",
                "1.0",
                "-f",
                "mp3",
                "pipe:1",
            ],
            capture_output=True,
        )
        self.assertEqual(proc.returncode, 0)
        with self.assertRaises(AudioValidationError):
            verify_clean_audio_bytes(proc.stdout, "ማይ።")

        # Garbage/corrupt bytes disguised with an ID3 header
        with self.assertRaises(AudioValidationError):
            verify_clean_audio_bytes(_fake_mp3(5), "ማይ።")


if __name__ == "__main__":
    unittest.main(verbosity=2)
