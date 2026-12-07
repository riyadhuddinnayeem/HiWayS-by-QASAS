"""Phone OTP generation, verification, Bangladesh phone normalization, and sliding-window rate limiting."""

from __future__ import annotations

import hashlib
import hmac
import re
import secrets
import time
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, status
from sqlalchemy import desc, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..models import OtpCode

# Bangladesh mobile numbers: 01[3-9]XXXXXXXX (11 digits), optionally prefixed with +88 or 88
_BD_PHONE_RE = re.compile(r"^(?:\+?88)?(01[3-9]\d{8})$")


def normalize_bd_phone(raw: str) -> str:
    """Normalize a Bangladesh mobile number to 11-digit 01XXXXXXXXX format, or raise 422."""
    cleaned = re.sub(r"[\s\-()]+", "", raw.strip())
    m = _BD_PHONE_RE.match(cleaned)
    if not m:
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_ENTITY,
            "Enter a valid Bangladesh mobile number (e.g. 017XXXXXXXX)",
        )
    return m.group(1)


def normalize_phone_optional(raw: str | None) -> str | None:
    if not raw or not raw.strip():
        return None
    cleaned = re.sub(r"[\s\-()]+", "", raw.strip())
    m = _BD_PHONE_RE.match(cleaned)
    return m.group(1) if m else raw.strip()


class SlidingWindowLimiter:
    """Lightweight in-memory sliding-window rate limiter (per process)."""

    def __init__(self) -> None:
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def check_and_record(self, key: str, max_hits: int, window_seconds: int, detail: str = "Too many requests") -> None:
        now_ts = time.monotonic()
        q = self._hits[key]
        cutoff = now_ts - window_seconds
        while q and q[0] < cutoff:
            q.popleft()
        if len(q) >= max_hits:
            raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, detail)
        q.append(now_ts)

    def check_only(self, key: str, max_hits: int, window_seconds: int, detail: str = "Too many requests") -> None:
        now_ts = time.monotonic()
        q = self._hits[key]
        cutoff = now_ts - window_seconds
        while q and q[0] < cutoff:
            q.popleft()
        if len(q) >= max_hits:
            raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, detail)

    def record(self, key: str) -> None:
        self._hits[key].append(time.monotonic())

    def reset(self, key: str | None = None) -> None:
        if key is None:
            self._hits.clear()
        else:
            self._hits.pop(key, None)


otp_send_limiter = SlidingWindowLimiter()
login_fail_limiter = SlidingWindowLimiter()


def _hash_otp(phone: str, purpose: str, code: str) -> str:
    secret = get_settings().secret_key.encode("utf-8")
    msg = f"{phone}:{purpose}:{code}".encode("utf-8")
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()


def _aware(dt: datetime) -> datetime:
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=timezone.utc)


async def create_otp(
    db: AsyncSession,
    phone: str,
    purpose: str = "login",
    *,
    skip_cooldown: bool = False,
) -> tuple[OtpCode, str]:
    """Generate and persist a 6-digit OTP, enforcing 60s resend cooldown and 3/15min rate limit."""
    settings = get_settings()
    norm_phone = normalize_bd_phone(phone)
    now_utc = datetime.now(timezone.utc)

    # 3 sends / 15 minutes per phone
    otp_send_limiter.check_and_record(
        f"otp:{norm_phone}",
        max_hits=3,
        window_seconds=15 * 60,
        detail="Too many OTP requests. Please wait 15 minutes before trying again.",
    )

    if not skip_cooldown:
        latest = await db.scalar(
            select(OtpCode)
            .where(OtpCode.phone == norm_phone, OtpCode.purpose == purpose)
            .order_by(desc(OtpCode.created_at))
            .limit(1)
        )
        if latest is not None:
            elapsed = (now_utc - _aware(latest.created_at)).total_seconds()
            if elapsed < settings.otp_resend_cooldown_seconds:
                wait_s = int(settings.otp_resend_cooldown_seconds - elapsed) + 1
                raise HTTPException(
                    status.HTTP_429_TOO_MANY_REQUESTS,
                    f"Please wait {wait_s} seconds before requesting another OTP.",
                )

    code = f"{secrets.randbelow(900000) + 100000}"
    otp = OtpCode(
        phone=norm_phone,
        purpose=purpose,
        code_hash=_hash_otp(norm_phone, purpose, code),
        attempts=0,
        max_attempts=5,
        expires_at=now_utc + timedelta(minutes=settings.otp_expire_minutes),
    )
    db.add(otp)
    await db.commit()
    await db.refresh(otp)
    return otp, code


async def verify_otp(db: AsyncSession, phone: str, code: str, purpose: str = "login") -> OtpCode:
    """Verify the latest active OTP for (phone, purpose). Marks it used on success."""
    norm_phone = normalize_bd_phone(phone)
    now_utc = datetime.now(timezone.utc)

    otp = await db.scalar(
        select(OtpCode)
        .where(
            OtpCode.phone == norm_phone,
            OtpCode.purpose == purpose,
            OtpCode.used_at.is_(None),
        )
        .order_by(desc(OtpCode.created_at))
        .limit(1)
    )
    if otp is None:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "No active OTP found. Request a new code.")
    if _aware(otp.expires_at) <= now_utc:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "OTP has expired. Request a new code.")
    if otp.attempts >= otp.max_attempts:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Maximum OTP attempts exceeded. Request a new code.")

    expected = _hash_otp(norm_phone, purpose, code.strip())
    if not hmac.compare_digest(otp.code_hash, expected):
        otp.attempts += 1
        await db.commit()
        remaining = max(0, otp.max_attempts - otp.attempts)
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            f"Invalid OTP code ({remaining} attempt(s) remaining).",
        )

    otp.used_at = now_utc
    await db.commit()
    return otp
