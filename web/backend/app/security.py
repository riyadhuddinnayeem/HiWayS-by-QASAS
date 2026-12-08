from __future__ import annotations

import hashlib
import secrets
from datetime import datetime, timedelta, timezone

import bcrypt
from fastapi import HTTPException, status
from jose import JWTError, jwt
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from .config import get_settings

ALGORITHM = "HS256"
MAX_PASSWORD_BYTES = 72  # bcrypt limit


def hash_password(password: str) -> str:
    raw = password.encode("utf-8")[:MAX_PASSWORD_BYTES]
    return bcrypt.hashpw(raw, bcrypt.gensalt()).decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    if not password_hash:
        return False
    raw = password.encode("utf-8")[:MAX_PASSWORD_BYTES]
    try:
        return bcrypt.checkpw(raw, password_hash.encode("utf-8"))
    except ValueError:
        return False


def create_access_token(user_id: int) -> str:
    settings = get_settings()
    expire = datetime.now(timezone.utc) + timedelta(minutes=settings.access_token_expire_minutes)
    return jwt.encode({"sub": str(user_id), "exp": expire}, settings.secret_key, algorithm=ALGORITHM)


def decode_access_token(token: str) -> int | None:
    try:
        payload = jwt.decode(token, get_settings().secret_key, algorithms=[ALGORITHM])
        return int(payload["sub"])
    except (JWTError, KeyError, ValueError):
        return None


def hash_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


async def issue_refresh_token(db: AsyncSession, user_id: int, family_id: str | None = None) -> str:
    """Create and persist a new rotating refresh token, returning the raw opaque token."""
    from .models import RefreshToken

    settings = get_settings()
    raw = secrets.token_urlsafe(48)
    fam = family_id or secrets.token_hex(16)
    rt = RefreshToken(
        user_id=user_id,
        token_hash=hash_token(raw),
        family_id=fam,
        expires_at=datetime.now(timezone.utc) + timedelta(days=settings.refresh_token_expire_days),
    )
    db.add(rt)
    await db.commit()
    return raw


async def rotate_refresh_token(db: AsyncSession, raw_token: str) -> tuple[int, str]:
    """Validate and rotate a refresh token. Replaying a revoked token revokes the entire token family."""
    from .models import RefreshToken

    now_utc = datetime.now(timezone.utc)
    th = hash_token(raw_token.strip())
    rt = await db.scalar(select(RefreshToken).where(RefreshToken.token_hash == th))
    if rt is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid refresh token")

    if rt.revoked_at is not None:
        # Possible token theft / replay: revoke entire family
        await db.execute(
            update(RefreshToken)
            .where(RefreshToken.family_id == rt.family_id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=now_utc)
        )
        await db.commit()
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Refresh token already used or revoked")

    exp = rt.expires_at if rt.expires_at.tzinfo is not None else rt.expires_at.replace(tzinfo=timezone.utc)
    if exp <= now_utc:
        rt.revoked_at = now_utc
        await db.commit()
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Refresh token expired")

    rt.revoked_at = now_utc
    await db.flush()
    new_raw = await issue_refresh_token(db, rt.user_id, family_id=rt.family_id)
    return rt.user_id, new_raw


async def revoke_all_refresh_tokens(db: AsyncSession, user_id: int) -> None:
    from .models import RefreshToken

    now_utc = datetime.now(timezone.utc)
    await db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=now_utc)
    )
    await db.commit()
