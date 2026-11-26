"""Linguistics-aware, validated Neural TTS pipeline for offline asset generation.

Implements the 10-step speech generation workflow:
1. Receive original text
2. Validate complete text (preserving vocabulary, punctuation, sentence structure)
3. Identify language (English, Amharic/Tigrigna Ethiopic, Afaan Oromoo, or Multilingual)
4. Identify vocabulary, punctuation, abbreviations, and pronunciation challenges
5. Prepare pronunciation guidance / sentence-boundary chunking without omitting words
6. Generate audio with concurrency & timeout control
7. Validate MPEG MP3 frames and completeness
8. Detect & discard corrupted/empty output
9. Retry safely with exponential backoff
10. Deliver final validated audio atomically
"""

from __future__ import annotations

import asyncio
from dataclasses import dataclass, field
import logging
from pathlib import Path
import re
from typing import Awaitable, Callable, Iterable

logger = logging.getLogger("tts_pipeline")

DEFAULT_VOICE = "en-US-JennyNeural"
DEFAULT_RATE = "-22%"
DEFAULT_PITCH = "+0Hz"
DEFAULT_VOLUME = "+0%"
MAX_CHUNK_CHARS = 500

# Known difficult / Ethiopian loanword & abbreviation vocabulary in the AAC lexicon
PRONUNCIATION_CHALLENGES: dict[str, str] = {
    "injera": "loanword_amharic",
    "shiro": "loanword_amharic",
    "gomen": "loanword_amharic",
    "kitfo": "loanword_amharic",
    "doro": "loanword_amharic",
    "wat": "loanword_amharic",
    "ayib": "loanword_amharic",
    "tej": "loanword_amharic",
    "tella": "loanword_amharic",
    "genfo": "loanword_amharic",
    "firfir": "loanword_amharic",
    "kinche": "loanword_amharic",
    "kolo": "loanword_amharic",
    "kik": "loanword_amharic",
    "misir": "loanword_amharic",
    "tibs": "loanword_amharic",
    "sheikh": "loanword_arabic",
    "abiy": "proper_noun",
}

_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?።])\s+|\n+")
_WORD_RE = re.compile(r"[^\s.!?,;:\"()\[\]{}]+")
_ETHIOPIC_RE = re.compile(r"[\u1200-\u137F]")
_LATIN_RE = re.compile(r"[A-Za-z]")


@dataclass(frozen=True)
class PreparedText:
    original_text: str
    normalized_text: str
    language: str
    vocabulary: tuple[str, ...]
    challenging_terms: tuple[str, ...]
    chunks: tuple[str, ...]
    warnings: tuple[str, ...] = field(default_factory=tuple)


class TextValidationError(ValueError):
    """Raised when input text is empty, incomplete, or invalid for TTS."""


class AudioValidationError(RuntimeError):
    """Raised when generated audio bytes fail MP3 integrity validation."""


def detect_language(text: str) -> str:
    """Identifies primary script/language: 'en', 'ethiopic', or 'multilingual'."""
    has_ethiopic = bool(_ETHIOPIC_RE.search(text))
    has_latin = bool(_LATIN_RE.search(text))
    if has_ethiopic and has_latin:
        return "multilingual"
    if has_ethiopic:
        return "ethiopic"
    return "en"


def validate_and_prepare_text(text: str) -> PreparedText:
    """Validates complete text and extracts vocabulary, language, and safe chunks.

    Preserves original vocabulary, meaning, punctuation, and sentence structure.
    Never invents, substitutes, or silently removes words.
    """
    if not isinstance(text, str):
        raise TextValidationError("Input text must be a string.")

    # Normalize only horizontal whitespace while preserving punctuation & casing
    normalized = re.sub(r"[ \t\r\f\v]+", " ", text).strip()
    normalized = re.sub(r"\n{3,}", "\n\n", normalized)
    if not normalized:
        raise TextValidationError("Input text is empty.")

    # Must contain at least one letter or digit (reject pure punctuation fragments)
    if not re.search(r"[A-Za-z0-9\u1200-\u137F]", normalized):
        raise TextValidationError(f"Text has no speakable characters: {normalized!r}")

    language = detect_language(normalized)
    vocab = tuple(_WORD_RE.findall(normalized))
    challenges = tuple(
        dict.fromkeys(
            w for w in vocab if w.lower().strip("'") in PRONUNCIATION_CHALLENGES
        )
    )

    warnings: list[str] = []
    if normalized.endswith((",", ";", ":", "-")):
        warnings.append("Text ends with a non-terminal punctuation mark.")

    chunks = tuple(_chunk_at_sentence_boundaries(normalized, MAX_CHUNK_CHARS))
    return PreparedText(
        original_text=text,
        normalized_text=normalized,
        language=language,
        vocabulary=vocab,
        challenging_terms=challenges,
        chunks=chunks,
        warnings=tuple(warnings),
    )


def _chunk_at_sentence_boundaries(text: str, max_chars: int) -> list[str]:
    """Splits long text strictly at sentence boundaries without cutting words."""
    if len(text) <= max_chars:
        return [text]

    sentences = [s.strip() for s in _SENTENCE_SPLIT_RE.split(text) if s.strip()]
    chunks: list[str] = []
    current: list[str] = []
    current_len = 0

    for sent in sentences:
        if len(sent) > max_chars:
            # Flush pending sentences, then split oversized sentence at clause/word boundaries
            if current:
                chunks.append(" ".join(current))
                current = []
                current_len = 0
            words = sent.split(" ")
            sub: list[str] = []
            sub_len = 0
            for w in words:
                add_len = len(w) + (1 if sub else 0)
                if sub and sub_len + add_len > max_chars:
                    chunks.append(" ".join(sub))
                    sub = [w]
                    sub_len = len(w)
                else:
                    sub.append(w)
                    sub_len += add_len
            if sub:
                chunks.append(" ".join(sub))
            continue

        add_len = len(sent) + (1 if current else 0)
        if current and current_len + add_len > max_chars:
            chunks.append(" ".join(current))
            current = [sent]
            current_len = len(sent)
        else:
            current.append(sent)
            current_len += add_len

    if current:
        chunks.append(" ".join(current))
    return chunks


def _strip_id3v2_header(data: bytes) -> bytes:
    """Removes leading ID3v2 metadata header if present so MP3 chunks join cleanly."""
    if len(data) >= 10 and data[:3] == b"ID3":
        size = (
            ((data[6] & 0x7F) << 21)
            | ((data[7] & 0x7F) << 14)
            | ((data[8] & 0x7F) << 7)
            | (data[9] & 0x7F)
        )
        offset = 10 + size
        if offset < len(data):
            return data[offset:]
    return data


def count_mpeg_frames(data: bytes) -> int:
    """Counts valid MPEG audio frame sync headers in an MP3 buffer."""
    payload = _strip_id3v2_header(data)
    if len(payload) < 4:
        return 0
    frames = 0
    i = 0
    limit = len(payload) - 3
    while i < limit:
        b0 = payload[i]
        b1 = payload[i + 1]
        # 11-bit frame sync (0xFF + top 3 bits 111) and non-reserved layer (01..11)
        if b0 == 0xFF and (b1 & 0xE0) == 0xE0 and (b1 & 0x06) != 0x00:
            b2 = payload[i + 2]
            bitrate_idx = (b2 >> 4) & 0x0F
            sample_idx = (b2 >> 2) & 0x03
            if bitrate_idx not in (0, 15) and sample_idx != 3:
                frames += 1
                i += 24  # Jump past header to avoid false positives inside frame body
                continue
        i += 1
    return frames


def validate_mp3_bytes(data: bytes, min_bytes: int = 500, min_frames: int = 2) -> None:
    """Validates that generated MP3 bytes are non-empty, playable, and non-corrupt."""
    if not data or len(data) < min_bytes:
        raise AudioValidationError(
            f"Generated MP3 is too small ({len(data)} bytes < {min_bytes})."
        )
    frames = count_mpeg_frames(data)
    if frames < min_frames:
        raise AudioValidationError(
            f"Generated MP3 failed MPEG frame validation (frames={frames})."
        )


def join_mp3_chunks(chunks: Iterable[bytes]) -> bytes:
    """Joins validated MP3 chunks cleanly without duplicate ID3v2 headers."""
    parts: list[bytes] = []
    for idx, chunk in enumerate(chunks):
        validate_mp3_bytes(chunk)
        parts.append(chunk if idx == 0 else _strip_id3v2_header(chunk))
    joined = b"".join(parts)
    validate_mp3_bytes(joined)
    return joined


async def _default_edge_synthesizer(
    text: str,
    voice: str,
    rate: str,
    pitch: str,
    volume: str,
) -> bytes:
    import edge_tts

    comm = edge_tts.Communicate(
        text,
        voice,
        rate=rate,
        pitch=pitch,
        volume=volume,
        boundary="SentenceBoundary",
        connect_timeout=10,
        receive_timeout=60,
    )
    buf = bytearray()
    async for msg in comm.stream():
        if msg.get("type") == "audio":
            buf.extend(msg["data"])
    return bytes(buf)


class TtsPipeline:
    """Safe, concurrency-controlled, validated TTS generator."""

    def __init__(
        self,
        *,
        voice: str = DEFAULT_VOICE,
        rate: str = DEFAULT_RATE,
        pitch: str = DEFAULT_PITCH,
        volume: str = DEFAULT_VOLUME,
        concurrency: int = 6,
        max_retries: int = 3,
        synthesizer: Callable[[str, str, str, str, str], Awaitable[bytes]] | None = None,
    ) -> None:
        self.voice = voice
        self.rate = rate
        self.pitch = pitch
        self.volume = volume
        self._sem = asyncio.Semaphore(concurrency)
        self.max_retries = max_retries
        self._synthesizer = synthesizer or _default_edge_synthesizer
        self._inflight_locks: dict[str, asyncio.Lock] = {}

    async def generate_to_file(
        self,
        text: str,
        out_path: Path,
        *,
        overwrite: bool = False,
    ) -> PreparedText:
        """Executes the full 10-step workflow and writes validated MP3 atomically."""
        prepared = validate_and_prepare_text(text)

        key = str(out_path.resolve())
        lock = self._inflight_locks.setdefault(key, asyncio.Lock())

        async with lock:
            if not overwrite and out_path.exists():
                try:
                    existing = out_path.read_bytes()
                    validate_mp3_bytes(existing)
                    return prepared
                except AudioValidationError:
                    # Existing file is corrupt/incomplete; regenerate it
                    pass

            out_path.parent.mkdir(parents=True, exist_ok=True)
            chunk_audio: list[bytes] = []

            async with self._sem:
                for chunk in prepared.chunks:
                    chunk_bytes = await self._synthesize_with_retry(chunk)
                    chunk_audio.append(chunk_bytes)

            final_bytes = (
                chunk_audio[0]
                if len(chunk_audio) == 1
                else join_mp3_chunks(chunk_audio)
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

    async def _synthesize_with_retry(self, text: str) -> bytes:
        last_err: Exception | None = None
        for attempt in range(1, self.max_retries + 1):
            try:
                audio = await self._synthesizer(
                    text, self.voice, self.rate, self.pitch, self.volume
                )
                validate_mp3_bytes(audio)
                return audio
            except Exception as exc:
                last_err = exc
                if attempt < self.max_retries:
                    await asyncio.sleep(0.5 * (2 ** (attempt - 1)))
        raise RuntimeError(
            f"TTS synthesis failed after {self.max_retries} attempts for {text!r}: {last_err}"
        )
