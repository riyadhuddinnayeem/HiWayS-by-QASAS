from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from .config import get_settings
from .database import get_db
from .models import DriverVerification, User
from .security import decode_access_token

bearer = HTTPBearer(auto_error=False)


async def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer),
    db: AsyncSession = Depends(get_db),
) -> User:
    unauthorized = HTTPException(status.HTTP_401_UNAUTHORIZED, "Not authenticated", headers={"WWW-Authenticate": "Bearer"})
    if creds is None:
        raise unauthorized
    user_id = decode_access_token(creds.credentials)
    if user_id is None:
        raise unauthorized
    user = await db.get(User, user_id)
    if user is None or not user.is_active:
        raise unauthorized
    return user


async def get_current_admin(user: User = Depends(get_current_user)) -> User:
    if not user.is_admin:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Admin access required")
    return user


def require_permission(code: str):
    async def checker(admin: User = Depends(get_current_admin)) -> User:
        if code not in (admin.permissions or []):
            raise HTTPException(status.HTTP_403_FORBIDDEN, f"Missing permission: {code}")
        return admin

    return checker


async def require_rider(user: User = Depends(get_current_user)) -> User:
    if not user.is_rider:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Turn on the rider role in your dashboard to request rides")
    return user


async def require_driver(user: User = Depends(get_current_user)) -> User:
    if not user.is_driver:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Turn on the driver role in your dashboard to bid on rides")
    return user


async def require_verified_driver(
    user: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
) -> User:
    """Enforce mandatory driver verification before bidding, accepting, or claiming rentals.

    Controlled by settings.require_driver_verification (True in production; False in legacy test fixture).
    """
    if not get_settings().require_driver_verification:
        return user
    v = await db.scalar(
        select(DriverVerification).where(
            DriverVerification.driver_id == user.id,
            DriverVerification.status == "approved",
        )
    )
    if v is None:
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "VERIFICATION_REQUIRED",
        )
    return user
