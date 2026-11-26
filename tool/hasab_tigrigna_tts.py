"""Hasab AI Text-to-Speech client for Afaan Tigrigna (tir / Lemlem).

Reads the API key from the HASAB_AI_API_KEY environment variable, requests
WAV speech from Hasab AI, transcodes to 24kHz mono 64kbps MP3 via ffmpeg,
and validates MPEG frames before atomic write.
"""

from __future__ import annotations

import asyncio
import json
import os
import shutil
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

from tts_pipeline import validate_mp3_bytes

HASAB_TTS_URL = "https://api.hasab.ai/api/v1/tts/synthesize"
DEFAULT_TIGRIGNA_SPEAKER = "Lemlem"
DEFAULT_FFMPEG_CANDIDATES = (
    r"C:\Program Files\Wondershare\drfone\ffmpeg.exe",
)


class HasabTtsError(RuntimeError):
    """Base error for Hasab AI TTS."""


class HasabInsufficientCreditsError(HasabTtsError):
    """Raised when Hasab AI rejects a request due to billing/credits (402)."""


def find_ffmpeg() -> str:
    env_path = os.environ.get("FFMPEG_PATH", "").strip()
    if env_path and Path(env_path).is_file():
        return env_path
    on_path = shutil.which("ffmpeg")
    if on_path:
        return on_path
    for cand in DEFAULT_FFMPEG_CANDIDATES:
        if Path(cand).is_file():
            return cand
    raise HasabTtsError(
        "ffmpeg not found on PATH or in FFMPEG_PATH; required to transcode Hasab AI WAV to MP3."
    )


def wav_bytes_to_mp3(wav_bytes: bytes, ffmpeg_path: str) -> bytes:
    if not wav_bytes or len(wav_bytes) < 44 or wav_bytes[:4] != b"RIFF":
        raise HasabTtsError(
            f"Expected RIFF WAV bytes from Hasab AI, got {len(wav_bytes)} bytes"
        )
    with tempfile.TemporaryDirectory(prefix="hasab_wav_") as tmp_dir:
        tmp = Path(tmp_dir)
        wav_path = tmp / "in.wav"
        mp3_path = tmp / "out.mp3"
        wav_path.write_bytes(wav_bytes)
        proc = subprocess.run(
            [
                ffmpeg_path,
                "-y",
                "-loglevel",
                "error",
                "-i",
                str(wav_path),
                "-ac",
                "1",
                "-ar",
                "24000",
                "-b:a",
                "64k",
                str(mp3_path),
            ],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0 or not mp3_path.is_file():
            raise HasabTtsError(
                f"ffmpeg transcode failed (code {proc.returncode}): {proc.stderr.strip()}"
            )
        mp3_bytes = mp3_path.read_bytes()
        validate_mp3_bytes(mp3_bytes)
        return mp3_bytes


class HasabTigrignaTtsClient:
    """Async Hasab AI Tigrigna TTS client with retries and MP3 transcoding."""

    def __init__(
        self,
        api_key: str | None = None,
        speaker_name: str = DEFAULT_TIGRIGNA_SPEAKER,
        concurrency: int = 3,
        max_retries: int = 4,
        timeout_seconds: float = 45.0,
    ) -> None:
        key = (api_key or os.environ.get("HASAB_AI_API_KEY", "")).strip()
        if not key:
            raise HasabTtsError(
                "Missing HASAB_AI_API_KEY environment variable."
            )
        self.api_key = key
        self.speaker_name = speaker_name
        self.ffmpeg_path = find_ffmpeg()
        self.max_retries = max_retries
        self.timeout_seconds = timeout_seconds
        self._sem = asyncio.Semaphore(max(1, concurrency))

    def _synthesize_wav_sync(self, text: str) -> bytes:
        payload = json.dumps(
            {
                "text": text,
                "language": "tir",
                "speaker_name": self.speaker_name,
            },
            ensure_ascii=False,
        ).encode("utf-8")
        req = urllib.request.Request(
            HASAB_TTS_URL,
            data=payload,
            method="POST",
            headers={
                "Authorization": f"Bearer {self.api_key}",
                "Content-Type": "application/json; charset=utf-8",
                "Accept": "audio/wav, audio/mpeg, application/json",
                "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=self.timeout_seconds) as resp:
                data = resp.read()
                ctype = (resp.headers.get("Content-Type") or "").lower()
                if "application/json" in ctype:
                    raise HasabTtsError(
                        f"Hasab AI returned JSON instead of audio: {data.decode('utf-8', 'replace')}"
                    )
                return data
        except urllib.error.HTTPError as err:
            body = err.read().decode("utf-8", "replace")
            if err.code == 402:
                raise HasabInsufficientCreditsError(
                    f"Hasab AI insufficient credits (HTTP 402): {body}"
                ) from err
            raise HasabTtsError(f"Hasab AI HTTP {err.code}: {body}") from err

    async def synthesize_mp3(self, text: str) -> bytes:
        clean = " ".join(text.strip().split())
        if not clean:
            raise ValueError("Cannot synthesize empty Tigrigna text.")
        last_exc: Exception | None = None
        async with self._sem:
            for attempt in range(self.max_retries):
                try:
                    wav_bytes = await asyncio.to_thread(
                        self._synthesize_wav_sync, clean
                    )
                    return await asyncio.to_thread(
                        wav_bytes_to_mp3, wav_bytes, self.ffmpeg_path
                    )
                except HasabInsufficientCreditsError:
                    raise
                except Exception as exc:
                    last_exc = exc
                    if attempt + 1 < self.max_retries:
                        await asyncio.sleep(1.5 * (2**attempt))
            raise HasabTtsError(
                f"Hasab AI failed after {self.max_retries} attempts for {clean!r}: {last_exc}"
            )

    async def synthesize_to_file(
        self, text: str, out_path: Path, slug_hint: str = ""
    ) -> Path:
        mp3_bytes = await self.synthesize_mp3(text)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = out_path.with_suffix(".mp3.tmp")
        tmp_path.write_bytes(mp3_bytes)
        tmp_path.replace(out_path)
        return out_path
