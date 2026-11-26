"""Addis AI Afaan Oromoo (Oromo) speech-generation client and pipeline.

Uses the official Addis AI Voice Generations API:
  POST https://api.addisassistant.com/api/v1/voice/generations
  Header: x-api-key: <ADDIS_AI_API_KEY>

Features:
- Reads credentials strictly from the ADDIS_AI_API_KEY environment variable.
- Preserves exact Afaan Oromoo (Qubee) text, apostrophes ('), doubled vowels,
  geminated consonants, and punctuation without rewriting or dropping words.
- Splits long text strictly at natural sentence boundaries and joins MP3 frames cleanly.
- Validates MPEG MP3 frames before writing atomically.
- Handles HTTP 402 (insufficient credits), 409 (in-progress), 429 (rate-limit),
  5xx errors, and network timeouts safely.
"""

from __future__ import annotations

import asyncio
import base64
from dataclasses import dataclass
import os
from pathlib import Path
import re
import time
import urllib.error
import urllib.request
import json

from tts_pipeline import (
    AudioValidationError,
    TextValidationError,
    _chunk_at_sentence_boundaries,
    join_mp3_chunks,
    validate_mp3_bytes,
)

ADDIS_VOICE_GENERATIONS_URL = (
    "https://api.addisassistant.com/api/v1/voice/generations"
)
ADDIS_VOICES_URL = "https://api.addisassistant.com/api/v1/voice/voices"

DEFAULT_OROMO_VOICE = "om-ayyaantuu"
DEFAULT_OUTPUT_FORMAT = "mp3_44100"
MAX_OROMO_CHUNK_CHARS = 350

SUPPORTED_OROMO_VOICES = {
    "om-leensaa",
    "om-hawi",
    "om-obse",
    "om-ayyaantuu",
    "om-bikila",
    "om-diriba",
    "om-leta",
    "om-ebba",
    "om-chala",
}

_OROMO_WORD_RE = re.compile(r"[A-Za-z']+(?:-[A-Za-z']+)*")


class AddisApiKeyMissingError(RuntimeError):
    """Raised when ADDIS_AI_API_KEY environment variable is not configured."""


class AddisInsufficientCreditsError(RuntimeError):
    """Raised on HTTP 402 / insufficient wallet balance."""


@dataclass(frozen=True)
class OromoPreparedText:
    original_text: str
    normalized_text: str
    vocabulary: tuple[str, ...]
    chunks: tuple[str, ...]


def get_addis_api_key(env_var: str = "ADDIS_AI_API_KEY") -> str:
    """Loads the Addis AI API key from environment variables without hardcoding."""
    key = os.environ.get(env_var, "").strip()
    if not key:
        raise AddisApiKeyMissingError(
            f"Missing {env_var} environment variable. "
            f"Set {env_var} before running Addis AI Oromo speech generation."
        )
    return key


def prepare_oromo_text(text: str) -> OromoPreparedText:
    """Validates and prepares Afaan Oromoo text while preserving Qubee orthography.

    - Normalizes only horizontal whitespace.
    - Preserves apostrophes ('), hyphens, casing, and terminal punctuation (? ! . ,).
    - Splits long paragraphs strictly at sentence boundaries.
    """
    if not isinstance(text, str):
        raise TextValidationError("Afaan Oromoo input text must be a string.")

    normalized = re.sub(r"[ \t\r\f\v]+", " ", text).strip()
    normalized = re.sub(r"\n{3,}", "\n\n", normalized)
    if not normalized:
        raise TextValidationError("Afaan Oromoo input text is empty.")

    if not re.search(r"[A-Za-z0-9]", normalized):
        raise TextValidationError(
            f"Afaan Oromoo input contains no speakable characters: {normalized!r}"
        )

    vocab = tuple(_OROMO_WORD_RE.findall(normalized))
    chunks = tuple(_chunk_at_sentence_boundaries(normalized, MAX_OROMO_CHUNK_CHARS))
    return OromoPreparedText(
        original_text=text,
        normalized_text=normalized,
        vocabulary=vocab,
        chunks=chunks,
    )


def _decode_audio_data_uri(audio_uri: str) -> bytes:
    if not audio_uri or "," not in audio_uri:
        raise AudioValidationError("Addis AI response missing base64 audio data URI.")
    b64 = audio_uri.split(",", 1)[1]
    try:
        return base64.b64decode(b64, validate=True)
    except Exception as exc:
        raise AudioValidationError(f"Invalid base64 audio payload: {exc}") from exc


def _post_generation_sync(
    *,
    api_key: str,
    text: str,
    voice_id: str,
    output_format: str,
    client_request_id: str,
    timeout_seconds: float,
) -> tuple[bytes, float | None]:
    payload = json.dumps(
        {
            "client_request_id": client_request_id,
            "voice_id": voice_id,
            "language": "om",
            "text": text,
            "output_format": output_format,
        },
        ensure_ascii=False,
    ).encode("utf-8")

    req = urllib.request.Request(
        ADDIS_VOICE_GENERATIONS_URL,
        data=payload,
        method="POST",
        headers={
            "x-api-key": api_key,
            "Content-Type": "application/json; charset=utf-8",
            "Accept": "application/json",
            "User-Agent": "EthiopianAAC-OromoTTS/1.0",
        },
    )

    try:
        with urllib.request.urlopen(req, timeout=timeout_seconds) as resp:
            body_bytes = resp.read()
    except urllib.error.HTTPError as err:
        err_body = err.read().decode("utf-8", errors="replace")
        if err.code == 402 or "insufficient" in err_body.lower() or "credit" in err_body.lower():
            raise AddisInsufficientCreditsError(
                f"Addis AI insufficient credits (HTTP {err.code}): {err_body}"
            ) from err
        raise RuntimeError(f"Addis AI HTTP {err.code}: {err_body}") from err

    parsed = json.loads(body_bytes.decode("utf-8"))
    data = parsed.get("data") or {}
    audio_bytes = _decode_audio_data_uri(data.get("audio", ""))
    validate_mp3_bytes(audio_bytes)
    usage = data.get("usage") or {}
    credits_left = usage.get("credits_remaining")
    return audio_bytes, float(credits_left) if credits_left is not None else None


class AddisOromoTtsClient:
    """Async, concurrency-safe Addis AI Afaan Oromoo speech generator."""

    def __init__(
        self,
        *,
        api_key: str | None = None,
        voice_id: str = DEFAULT_OROMO_VOICE,
        output_format: str = DEFAULT_OUTPUT_FORMAT,
        concurrency: int = 2,
        max_retries: int = 3,
        timeout_seconds: float = 45.0,
    ) -> None:
        self.api_key = api_key if api_key is not None else get_addis_api_key()
        self.voice_id = voice_id
        self.output_format = output_format
        self._sem = asyncio.Semaphore(concurrency)
        self.max_retries = max_retries
        self.timeout_seconds = timeout_seconds
        self._inflight_locks: dict[str, asyncio.Lock] = {}
        self.last_credits_remaining: float | None = None

    async def synthesize_to_file(
        self,
        text: str,
        out_path: Path,
        *,
        overwrite: bool = False,
        slug_hint: str = "clip",
    ) -> OromoPreparedText:
        """Generates validated Afaan Oromoo MP3 audio for [text] and saves atomically."""
        prepared = prepare_oromo_text(text)

        key = str(out_path.resolve())
        lock = self._inflight_locks.setdefault(key, asyncio.Lock())

        async with lock:
            if not overwrite and out_path.exists():
                try:
                    validate_mp3_bytes(out_path.read_bytes())
                    return prepared
                except AudioValidationError:
                    pass

            out_path.parent.mkdir(parents=True, exist_ok=True)
            chunk_audios: list[bytes] = []

            async with self._sem:
                for idx, chunk in enumerate(prepared.chunks):
                    req_id = f"aac_om_{slug_hint}_{idx}_{int(time.time() * 1000)}"
                    audio_bytes = await self._generate_chunk_with_retry(
                        chunk=chunk,
                        client_request_id=req_id,
                    )
                    chunk_audios.append(audio_bytes)

            final_bytes = (
                chunk_audios[0]
                if len(chunk_audios) == 1
                else join_mp3_chunks(chunk_audios)
            )
            validate_mp3_bytes(final_bytes)

            tmp_path = out_path.with_suffix(".mp3.tmp")
            try:
                tmp_path.write_bytes(final_bytes)
                tmp_path.replace(out_path)
            except Exception:
                if tmp_path.exists():
                    tmp_path.unlink(missing_ok=True)
                raise

            return prepared

    async def _generate_chunk_with_retry(
        self,
        *,
        chunk: str,
        client_request_id: str,
    ) -> bytes:
        last_err: Exception | None = None
        for attempt in range(1, self.max_retries + 1):
            try:
                audio_bytes, credits_left = await asyncio.to_thread(
                    _post_generation_sync,
                    api_key=self.api_key,
                    text=chunk,
                    voice_id=self.voice_id,
                    output_format=self.output_format,
                    client_request_id=client_request_id,
                    timeout_seconds=self.timeout_seconds,
                )
                if credits_left is not None:
                    self.last_credits_remaining = credits_left
                return audio_bytes
            except AddisInsufficientCreditsError:
                raise
            except Exception as exc:
                last_err = exc
                if attempt < self.max_retries:
                    await asyncio.sleep(1.5 * attempt)

        raise RuntimeError(
            f"Addis AI Oromo synthesis failed after {self.max_retries} attempts for {chunk!r}: {last_err}"
        )
