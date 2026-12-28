"""FastAPI HTTP service for Python QR & JS-page receipt verification."""

from __future__ import annotations

import hmac
import os
from fastapi import FastAPI, Header, HTTPException  # type: ignore[import-not-found]
from pydantic import BaseModel  # type: ignore[import-not-found]

from verifier import verify_receipt_image

app = FastAPI(title="Ethiopian AAC Python Receipt Verifier", version="1.0.0")


class VerifyRequest(BaseModel):
    receipt_image: str
    expected_reference: str | None = None
    expected_amount_birr: float | None = None


def _check_auth(authorization: str | None) -> None:
    secret = os.environ.get("VERIFIER_SECRET", "").strip()
    if not secret:
        return
    token = ""
    if authorization and authorization.lower().startswith("bearer "):
        token = authorization[7:].strip()
    if not token or not hmac.compare_digest(token, secret):
        raise HTTPException(status_code=401, detail="Unauthorized")


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/verify")
async def verify(req: VerifyRequest, authorization: str | None = Header(default=None)) -> dict:
    _check_auth(authorization)
    try:
        res = await verify_receipt_image(
            req.receipt_image,
            expected_reference=req.expected_reference,
            expected_amount_birr=req.expected_amount_birr,
        )
        return res.to_dict()
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
