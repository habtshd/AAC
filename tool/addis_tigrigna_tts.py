"""Addis AI Tigrinya (ti) speech-generation client and pipeline.

Uses the official Addis AI Voice Generations API:
  POST https://api.addisassistant.com/api/v1/voice/generations
  Header: x-api-key: <ADDIS_AI_API_KEY>

Default voice: ``ti-freweyni`` (Freweyni — calm, warm female Tigrinya voice).
"""

from __future__ import annotations

import asyncio
from dataclasses import dataclass
import json
from pathlib import Path
import re
import shutil
import subprocess
import time
import urllib.error
import urllib.request

from addis_oromo_tts import (
    ADDIS_VOICE_GENERATIONS_URL,
    AddisInsufficientCreditsError,
    _decode_audio_data_uri,
    get_addis_api_key,
)
from tts_pipeline import (
    AudioValidationError,
    TextValidationError,
    _chunk_at_sentence_boundaries,
    join_mp3_chunks,
    validate_mp3_bytes,
)

DEFAULT_TIGRIGNA_VOICE = "ti-freweyni"
DEFAULT_OUTPUT_FORMAT = "mp3_44100"
MAX_TIGRIGNA_CHUNK_CHARS = 350

SUPPORTED_TIGRIGNA_VOICES = {
    "ti-freweyni",
    "ti-merhawit",
    "ti-saba",
    "ti-abraha",
    "ti-gebrehiwot",
    "ti-hagos",
    "ti-luwam",
    "ti-tesfay",
    "ti-haile",
    "ti-mebrahtu",
    "ti-goitom",
    "ti-yemane",
    "ti-teklay",
    "ti-mehret",
    "ti-haben",
    "ti-yonas",
    "ti-rahel",
    "ti-berhane",
    "ti-danait",
    "ti-filimon",
    "ti-senait",
}

_SPEAKABLE_TI_RE = re.compile(r"[A-Za-z0-9\u1200-\u135A\u1369-\u137C\u1380-\u1399\u2D80-\u2DDF]")
_TIGRIGNA_WORD_RE = re.compile(r"[^\s.!?,;:\"()\[\]{}፣።፤፥፧]+")
_FFMPEG_CANDIDATES = (r"C:\Program Files\Wondershare\drfone\ffmpeg.exe",)
_DURATION_RE = re.compile(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)")
_SAMPLES_RE = re.compile(r"n_samples:\s*(\d+)")
_MEAN_VOL_RE = re.compile(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB")
_MAX_VOL_RE = re.compile(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB")


def find_optional_ffmpeg() -> str | None:
    on_path = shutil.which("ffmpeg")
    if on_path:
        return on_path
    for cand in _FFMPEG_CANDIDATES:
        if Path(cand).is_file():
            return cand
    return None


def verify_clean_audio_bytes(
    mp3_bytes: bytes,
    expected_text: str,
    *,
    ffmpeg_path: str | None = None,
) -> None:
    """Validates MP3 frame structure and decoded waveform cleanliness.

    Rejects corrupt streams, silent/near-silent outputs, truncated blips, and
    runaway TTS hallucinations before any file is written or marked complete.
    """
    validate_mp3_bytes(mp3_bytes)
    exe = ffmpeg_path if ffmpeg_path is not None else find_optional_ffmpeg()
    if not exe:
        return

    proc = subprocess.run(
        [
            exe,
            "-hide_banner",
            "-nostdin",
            "-v",
            "info",
            "-i",
            "pipe:0",
            "-af",
            "volumedetect",
            "-f",
            "null",
            "-",
        ],
        input=mp3_bytes,
        capture_output=True,
    )
    stderr = proc.stderr.decode("utf-8", errors="replace")
    if proc.returncode != 0:
        raise AudioValidationError(
            f"ffmpeg decode failed (code {proc.returncode}): {stderr.strip()[:240]}"
        )

    samples_matches = _SAMPLES_RE.findall(stderr)
    n_samples = int(samples_matches[-1]) if samples_matches else 0
    if n_samples <= 0:
        raise AudioValidationError("Decoded audio contains zero samples.")

    dur_match = _DURATION_RE.search(stderr)
    if dur_match:
        h, m, s = dur_match.groups()
        duration_s = int(h) * 3600 + int(m) * 60 + float(s)
        if duration_s < 0.18:
            raise AudioValidationError(
                f"Audio too short ({duration_s:.2f}s < 0.18s); likely truncated."
            )
        max_allowed_s = max(8.0, len(expected_text) * 0.45 + 3.5)
        if duration_s > max_allowed_s:
            raise AudioValidationError(
                f"Audio duration ({duration_s:.2f}s > {max_allowed_s:.1f}s) suggests TTS hallucination/noise."
            )

    max_vol_m = _MAX_VOL_RE.search(stderr)
    mean_vol_m = _MEAN_VOL_RE.search(stderr)
    if max_vol_m and float(max_vol_m.group(1)) < -38.0:
        raise AudioValidationError(
            f"Audio peak volume too low ({max_vol_m.group(1)} dB); silent output."
        )
    if mean_vol_m and float(mean_vol_m.group(1)) < -55.0:
        raise AudioValidationError(
            f"Audio mean volume too low ({mean_vol_m.group(1)} dB); silent/noise output."
        )


@dataclass(frozen=True)
class TigrignaPreparedText:
    original_text: str
    normalized_text: str
    vocabulary: tuple[str, ...]
    chunks: tuple[str, ...]


def prepare_tigrigna_text(text: str) -> TigrignaPreparedText:
    """Validates and normalizes Tigrinya text while preserving Ge'ez orthography."""
    if not isinstance(text, str):
        raise TextValidationError("Tigrinya input text must be a string.")

    normalized = re.sub(r"[ \t\r\f\v]+", " ", text).strip()
    normalized = re.sub(r"\n{3,}", "\n\n", normalized)
    if not normalized:
        raise TextValidationError("Tigrinya input text is empty.")

    if not _SPEAKABLE_TI_RE.search(normalized):
        raise TextValidationError(
            f"Tigrinya input contains no speakable characters: {normalized!r}"
        )

    vocab = tuple(_TIGRIGNA_WORD_RE.findall(normalized))
    chunks = tuple(_chunk_at_sentence_boundaries(normalized, MAX_TIGRIGNA_CHUNK_CHARS))
    return TigrignaPreparedText(
        original_text=text,
        normalized_text=normalized,
        vocabulary=vocab,
        chunks=chunks,
    )


class AddisNonRetryableError(RuntimeError):
    """Raised on 4xx client errors (400/401/403/404/422) that should not retry."""


def _post_tigrigna_generation_sync(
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
            "language": "ti",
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
            "User-Agent": "EthiopianAAC-TigrignaTTS/1.0",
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
        if err.code in (400, 401, 403, 404, 422):
            raise AddisNonRetryableError(
                f"Addis AI HTTP {err.code}: {err_body}"
            ) from err
        raise RuntimeError(f"Addis AI HTTP {err.code}: {err_body}") from err

    parsed = json.loads(body_bytes.decode("utf-8"))
    data = parsed.get("data") or {}
    audio_bytes = _decode_audio_data_uri(data.get("audio", ""))
    validate_mp3_bytes(audio_bytes)
    usage = data.get("usage") or {}
    credits_left = usage.get("credits_remaining")
    return audio_bytes, float(credits_left) if credits_left is not None else None


class AddisTigrignaTtsClient:
    """Async, concurrency-safe Addis AI Tigrinya speech generator."""

    def __init__(
        self,
        *,
        api_key: str | None = None,
        voice_id: str = DEFAULT_TIGRIGNA_VOICE,
        output_format: str = DEFAULT_OUTPUT_FORMAT,
        concurrency: int = 3,
        max_retries: int = 3,
        timeout_seconds: float = 45.0,
    ) -> None:
        if voice_id not in SUPPORTED_TIGRIGNA_VOICES:
            raise ValueError(
                f"Unsupported Tigrinya voice_id {voice_id!r}. "
                f"Choose one of: {sorted(SUPPORTED_TIGRIGNA_VOICES)}"
            )
        self.api_key = api_key if api_key is not None else get_addis_api_key()
        self.voice_id = voice_id
        self.output_format = output_format
        self._sem = asyncio.Semaphore(max(1, concurrency))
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
    ) -> TigrignaPreparedText:
        """Generates validated Tigrinya MP3 audio for [text] and saves atomically."""
        prepared = prepare_tigrigna_text(text)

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
                    req_id = f"aac_ti_{slug_hint}_{idx}_{int(time.time() * 1000)}"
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
            await asyncio.to_thread(verify_clean_audio_bytes, final_bytes, prepared.normalized_text)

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
                    _post_tigrigna_generation_sync,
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
            except (AddisInsufficientCreditsError, AddisNonRetryableError, AudioValidationError):
                raise
            except Exception as exc:
                last_err = exc
                if attempt < self.max_retries:
                    await asyncio.sleep(1.5 * attempt)

        raise RuntimeError(
            f"Addis AI Tigrinya synthesis failed after {self.max_retries} attempts for {chunk!r}: {last_err}"
        )
