"""Secure Python QR-code, image, and JS-page receipt extractor/verifier.

Supports:
  1. Multi-pass QR decoding (pyzbar + OpenCV QRCodeDetector on enhanced crops).
  2. Safe JS-rendered page inspection (Playwright Chromium with httpx fallback).
  3. SSRF protection (HTTPS-only, public IP check, bank domain allowlist).
  4. Loop/cycle protection when a QR code points to a JS page that embeds
     another QR code (max_hops + visited set).
  5. Structured extraction of Ethiopian bank / Telebirr fields (reference,
     amount in ETB/Birr, status, timestamp).
"""

from __future__ import annotations

import base64
import io
import ipaddress
import json
import os
import re
import socket
import sys
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

try:
    from PIL import Image, ImageOps
except ImportError:  # pragma: no cover
    Image = None
    ImageOps = None

try:
    import cv2
    import numpy as np
except ImportError:  # pragma: no cover
    cv2 = None
    np = None

try:
    from pyzbar.pyzbar import decode as zbar_decode
except ImportError:  # pragma: no cover
    zbar_decode = None

try:
    import httpx
except ImportError:  # pragma: no cover
    httpx = None

DEFAULT_ALLOWED_DOMAINS = (
    "cbe.com.et",
    "apps.cbe.com.et",
    "ethiotelecom.et",
    "transactioninfo.ethiotelecom.et",
    "telebirr.et",
    "awashbank.com",
    "dashenbanksc.com",
    "bankofabyssinia.com",
)

MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_HOPS = 3

_REF_PATTERNS = (
    re.compile(r"\b(FT[0-9A-Z]{6,20})\b", re.IGNORECASE),
    re.compile(r"(?:Transaction\s*(?:ID|No|Ref(?:erence)?)|Ref(?:erence)?\s*(?:No|ID)?|Receipt\s*No)\s*[:#-]?\s*([A-Z0-9-]{4,32})", re.IGNORECASE),
)
_AMOUNT_PATTERN = re.compile(
    r"(?:ETB|Birr|Br)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)|([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(?:ETB|Birr|Br)\b",
    re.IGNORECASE,
)


@dataclass
class VerificationResult:
    ok: bool
    qr_urls: list[str] = field(default_factory=list)
    visited_urls: list[str] = field(default_factory=list)
    loop_detected: bool = False
    extracted_reference: str | None = None
    extracted_amount_birr: float | None = None
    reference_matches: bool | None = None
    amount_matches: bool | None = None
    page_title: str | None = None
    raw_text_preview: str = ""
    warnings: list[str] = field(default_factory=list)

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


def allowed_domains() -> tuple[str, ...]:
    env = os.environ.get("ALLOWED_RECEIPT_DOMAINS", "").strip()
    if not env:
        return DEFAULT_ALLOWED_DOMAINS
    return tuple(d.strip().lower() for d in env.split(",") if d.strip())


def is_safe_receipt_url(url: str, domains: tuple[str, ...] | None = None) -> tuple[bool, str]:
    """Validate HTTPS scheme, domain allowlist, and non-private DNS resolution."""
    try:
        parsed = urlparse(url.strip())
    except Exception:
        return False, "invalid_url"
    if parsed.scheme != "https":
        return False, f"disallowed_scheme:{parsed.scheme}"
    host = (parsed.hostname or "").lower().rstrip(".")
    if not host:
        return False, "missing_host"

    allow = domains or allowed_domains()
    if not any(host == d or host.endswith("." + d) for d in allow):
        return False, f"disallowed_domain:{host}"

    try:
        infos = socket.getaddrinfo(host, parsed.port or 443, type=socket.SOCK_STREAM)
        for info in infos:
            ip_str = info[4][0]
            ip_obj = ipaddress.ip_address(ip_str)
            if (
                ip_obj.is_private
                or ip_obj.is_loopback
                or ip_obj.is_link_local
                or ip_obj.is_multicast
                or ip_obj.is_reserved
            ):
                return False, f"blocked_ip:{ip_str}"
    except socket.gaierror:
        return False, "dns_lookup_failed"
    return True, "ok"


def decode_image_bytes(data_or_b64: str | bytes) -> bytes:
    if isinstance(data_or_b64, (bytes, bytearray)):
        raw = bytes(data_or_b64)
    else:
        s = data_or_b64.strip()
        if s.startswith("data:"):
            _, _, s = s.partition(",")
        raw = base64.b64decode(s, validate=True)
    if len(raw) == 0 or len(raw) > MAX_IMAGE_BYTES:
        raise ValueError("Receipt image is empty or exceeds 5 MB limit.")
    return raw


def decode_qr_codes(image_bytes: bytes) -> list[str]:
    """Multi-pass QR decoder using pyzbar and OpenCV QRCodeDetector."""
    img = Image.open(io.BytesIO(image_bytes)).convert("RGB")
    candidates: list[Image.Image] = [img, ImageOps.grayscale(img)]

    w, h = img.size
    if max(w, h) < 1200:
        candidates.append(img.resize((w * 2, h * 2), Image.Resampling.BICUBIC))
    # Bottom half crop where bank receipts commonly place the QR code.
    candidates.append(img.crop((0, h // 2, w, h)))

    found: list[str] = []
    seen: set[str] = set()

    def _add(val: str | None) -> None:
        if not val:
            return
        v = val.strip()
        if v and v not in seen:
            seen.add(v)
            found.append(v)

    for cand in candidates:
        if zbar_decode is not None:
            for item in zbar_decode(cand):
                try:
                    _add(item.data.decode("utf-8", errors="replace"))
                except Exception:
                    pass
        if cv2 is not None and np is not None:
            arr = np.array(cand)
            detector = cv2.QRCodeDetector()
            val, _, _ = detector.detectAndDecode(arr)
            _add(val)
            if not val and len(arr.shape) == 3:
                gray = cv2.cvtColor(arr, cv2.COLOR_RGB2GRAY)
                thresh = cv2.adaptiveThreshold(
                    gray, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY, 31, 5
                )
                val2, _, _ = detector.detectAndDecode(thresh)
                _add(val2)
    return found


def extract_receipt_fields(text: str) -> tuple[str | None, float | None]:
    """Extract Ethiopian bank / Telebirr reference and amount from text."""
    ref: str | None = None
    for pat in _REF_PATTERNS:
        m = pat.search(text)
        if m:
            ref = m.group(1).strip()
            break

    amount: float | None = None
    for m in _AMOUNT_PATTERN.finditer(text):
        num_str = (m.group(1) or m.group(2) or "").replace(",", "")
        try:
            val = float(num_str)
            if val > 0:
                amount = val
                break
        except ValueError:
            continue
    return ref, amount


async def fetch_js_page_and_nested_qr(url: str) -> tuple[str, str, list[str], list[str]]:
    """Fetch a JS-rendered verification page safely and extract text + nested QRs.

    Returns (title, visible_text, nested_qr_values, warnings).
    """
    warnings: list[str] = []
    try:
        from playwright.async_api import async_playwright  # type: ignore[import-not-found]

        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True)
            try:
                context = await browser.new_context(ignore_https_errors=False)
                page = await context.new_page()
                await page.goto(url, wait_until="networkidle", timeout=15000)
                title = await page.title()
                text = await page.inner_text("body")
                screenshot = await page.screenshot(full_page=True)
                nested_qrs = decode_qr_codes(screenshot)
                return title, text, nested_qrs, warnings
            finally:
                await browser.close()
    except ImportError:
        warnings.append("playwright_not_installed_using_httpx")
    except Exception as exc:
        warnings.append(f"playwright_error:{type(exc).__name__}")

    if httpx is None:
        warnings.append("httpx_not_installed")
        return "", "", [], warnings

    async with httpx.AsyncClient(follow_redirects=False, timeout=15.0) as client:
        resp = await client.get(url)
        body = resp.text
        plain = re.sub(r"<[^>]+>", " ", body)
        plain = re.sub(r"\s+", " ", plain).strip()
        return "", plain, [], warnings


async def verify_receipt_image(
    data_or_b64: str | bytes,
    *,
    expected_reference: str | None = None,
    expected_amount_birr: float | None = None,
    max_hops: int = MAX_HOPS,
) -> VerificationResult:
    raw = decode_image_bytes(data_or_b64)
    qr_values = decode_qr_codes(raw)
    res = VerificationResult(ok=True, qr_urls=qr_values)

    queue = [u for u in qr_values if u.startswith("https://") or u.startswith("http://")]
    visited: set[str] = set()
    collected_text: list[str] = []

    hops = 0
    while queue and hops < max_hops:
        url = queue.pop(0)
        if url in visited:
            res.loop_detected = True
            res.warnings.append(f"loop_detected:{url}")
            continue
        safe, reason = is_safe_receipt_url(url)
        if not safe:
            res.warnings.append(f"skipped_unsafe_url:{reason}")
            continue
        visited.add(url)
        res.visited_urls.append(url)
        hops += 1

        title, text, nested_qrs, warns = await fetch_js_page_and_nested_qr(url)
        res.warnings.extend(warns)
        if title and not res.page_title:
            res.page_title = title
        if text:
            collected_text.append(text)
        for nq in nested_qrs:
            if nq in visited:
                res.loop_detected = True
                res.warnings.append(f"nested_qr_loop:{nq}")
            elif nq.startswith("https://") and nq not in queue:
                queue.append(nq)

    combined = "\n".join(collected_text)
    res.raw_text_preview = combined[:500]
    ref, amt = extract_receipt_fields(combined)
    res.extracted_reference = ref
    res.extracted_amount_birr = amt

    if expected_reference and ref:
        res.reference_matches = expected_reference.strip().upper() == ref.upper()
    if expected_amount_birr is not None and amt is not None:
        res.amount_matches = abs(amt - float(expected_amount_birr)) <= 1.0

    return res


if __name__ == "__main__":
    import asyncio

    if len(sys.argv) < 2:
        print("Usage: python verifier.py <image_path>")
        sys.exit(1)
    img_bytes = Path(sys.argv[1]).read_bytes()
    out = asyncio.run(verify_receipt_image(img_bytes))
    print(json.dumps(out.to_dict(), indent=2, ensure_ascii=False))
