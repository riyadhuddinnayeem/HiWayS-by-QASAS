import secrets

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import get_db
from ..deps import get_current_user
from ..models import RefreshToken, User
from ..schemas import (
    ForgotPasswordIn,
    LoginIn,
    OtpSendIn,
    OtpVerifyIn,
    PasswordChangeIn,
    ProfileUpdateIn,
    RefreshTokenIn,
    RegisterIn,
    ResetPasswordIn,
    TokenOut,
    UserOut,
)
from ..security import (
    create_access_token,
    hash_password,
    hash_token,
    issue_refresh_token,
    revoke_all_refresh_tokens,
    rotate_refresh_token,
    verify_password,
)
from ..services.otp import (
    create_otp,
    login_fail_limiter,
    normalize_bd_phone,
    normalize_phone_optional,
    verify_otp,
)
from ..services.serialize import now

router = APIRouter(prefix="/api/auth", tags=["auth"])


@router.post("/register", response_model=TokenOut, status_code=status.HTTP_201_CREATED)
async def register(body: RegisterIn, db: AsyncSession = Depends(get_db)):
    norm_phone = normalize_phone_optional(body.phone)
    clauses = [User.username == body.username, User.email == body.email]
    if norm_phone:
        clauses.append(User.phone == norm_phone)
    existing = await db.scalar(select(User).where(or_(*clauses)))
    if existing:
        if existing.username == body.username:
            field = "Username"
        elif existing.email == body.email:
            field = "Email"
        else:
            field = "Phone number"
        raise HTTPException(status.HTTP_409_CONFLICT, f"{field} is already registered")

    user = User(
        full_name=body.full_name.strip(),
        username=body.username,
        email=body.email,
        phone=norm_phone,
        password_hash=hash_password(body.password),
        is_rider="rider" in body.roles,
        is_driver="driver" in body.roles,
        driving_license=(body.driving_license or None),
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)
    refresh = await issue_refresh_token(db, user.id)
    return TokenOut(
        access_token=create_access_token(user.id),
        refresh_token=refresh,
        user=UserOut.model_validate(user),
    )


@router.post("/login", response_model=TokenOut)
async def login(body: LoginIn, request: Request, db: AsyncSession = Depends(get_db)):
    ident = body.identifier.strip().lower()
    norm_phone = normalize_phone_optional(body.identifier)
    client_ip = request.client.host if request.client else "unknown"
    fail_key = f"login:{client_ip}:{ident}"
    login_fail_limiter.check_only(
        fail_key,
        max_hits=10,
        window_seconds=15 * 60,
        detail="Too many failed login attempts. Please wait 15 minutes.",
    )

    clauses = [User.username == ident, User.email == ident]
    if norm_phone:
        clauses.append(User.phone == norm_phone)
    user = await db.scalar(select(User).where(or_(*clauses)))
    if user is None or not verify_password(body.password, user.password_hash):
        login_fail_limiter.record(fail_key)
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Wrong username or password")
    if not user.is_active:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This account has been deactivated")

    refresh = await issue_refresh_token(db, user.id)
    return TokenOut(
        access_token=create_access_token(user.id),
        refresh_token=refresh,
        user=UserOut.model_validate(user),
    )


@router.post("/otp/send")
async def send_otp(body: OtpSendIn, db: AsyncSession = Depends(get_db)):
    settings = get_settings()
    otp, code = await create_otp(db, body.phone, purpose=body.purpose)
    out: dict = {
        "sent": True,
        "phone": otp.phone,
        "purpose": otp.purpose,
        "expires_in_seconds": settings.otp_expire_minutes * 60,
    }
    if settings.otp_debug_echo:
        out["debug_code"] = code
    return out


@router.post("/otp/verify", response_model=TokenOut)
async def verify_otp_endpoint(body: OtpVerifyIn, db: AsyncSession = Depends(get_db)):
    otp = await verify_otp(db, body.phone, body.code, purpose=body.purpose)
    user = await db.scalar(select(User).where(User.phone == otp.phone))

    if user is None:
        if body.purpose not in ("login", "register"):
            raise HTTPException(status.HTTP_404_NOT_FOUND, "No account found for this phone number")
        roles = body.roles or ["rider"]
        username = f"u_{otp.phone[-6:]}_{secrets.token_hex(2)}"
        user = User(
            full_name=(body.full_name or "HiWayS User").strip(),
            username=username,
            email=None,
            phone=otp.phone,
            phone_verified=True,
            password_hash="",
            is_rider="rider" in roles,
            is_driver="driver" in roles,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)
    else:
        if not user.is_active:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "This account has been deactivated")
        if not user.phone_verified:
            user.phone_verified = True
            await db.commit()
            await db.refresh(user)

    refresh = await issue_refresh_token(db, user.id)
    return TokenOut(
        access_token=create_access_token(user.id),
        refresh_token=refresh,
        user=UserOut.model_validate(user),
    )


@router.post("/forgot-password")
async def forgot_password(body: ForgotPasswordIn, db: AsyncSession = Depends(get_db)):
    settings = get_settings()
    norm_phone = normalize_bd_phone(body.phone)
    user = await db.scalar(select(User).where(User.phone == norm_phone))
    out: dict = {"sent": True, "message": "If an account exists for this phone, a reset code has been sent."}
    if user is not None:
        _, code = await create_otp(db, norm_phone, purpose="reset_password")
        if settings.otp_debug_echo:
            out["debug_code"] = code
    return out


@router.post("/reset-password", status_code=status.HTTP_204_NO_CONTENT)
async def reset_password(body: ResetPasswordIn, db: AsyncSession = Depends(get_db)):
    otp = await verify_otp(db, body.phone, body.code, purpose="reset_password")
    user = await db.scalar(select(User).where(User.phone == otp.phone))
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Account not found")
    user.password_hash = hash_password(body.new_password)
    await db.commit()
    await revoke_all_refresh_tokens(db, user.id)


@router.post("/refresh", response_model=TokenOut)
async def refresh_token(body: RefreshTokenIn, db: AsyncSession = Depends(get_db)):
    user_id, new_refresh = await rotate_refresh_token(db, body.refresh_token)
    user = await db.get(User, user_id)
    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Account is inactive")
    return TokenOut(
        access_token=create_access_token(user.id),
        refresh_token=new_refresh,
        user=UserOut.model_validate(user),
    )


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(body: RefreshTokenIn, db: AsyncSession = Depends(get_db)):
    rt = await db.scalar(select(RefreshToken).where(RefreshToken.token_hash == hash_token(body.refresh_token.strip())))
    if rt is not None and rt.revoked_at is None:
        rt.revoked_at = now()
        await db.commit()


@router.get("/me", response_model=UserOut)
async def me(user: User = Depends(get_current_user)):
    return user


@router.patch("/me", response_model=UserOut)
async def update_me(body: ProfileUpdateIn, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    data = body.model_dump(exclude_unset=True)
    new_rider = data.get("is_rider", user.is_rider)
    new_driver = data.get("is_driver", user.is_driver)
    if not (new_rider or new_driver):
        raise HTTPException(422, "Keep at least one role (rider or driver) turned on")
    if "phone" in data and data["phone"]:
        norm_phone = normalize_phone_optional(data["phone"])
        if norm_phone != user.phone:
            clash = await db.scalar(select(User.id).where(User.phone == norm_phone, User.id != user.id))
            if clash is not None:
                raise HTTPException(status.HTTP_409_CONFLICT, "Phone number is already registered")
            data["phone"] = norm_phone
            user.phone_verified = False
    for key, value in data.items():
        if key in ("is_rider", "is_driver"):
            value = bool(value)
        elif isinstance(value, str):
            value = value.strip() or None if key != "full_name" else value.strip()
        setattr(user, key, value)
    await db.commit()
    await db.refresh(user)
    return user


@router.post("/change-password", status_code=status.HTTP_204_NO_CONTENT)
async def change_password(body: PasswordChangeIn, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    if not verify_password(body.current_password, user.password_hash):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Current password is incorrect")
    user.password_hash = hash_password(body.new_password)
    await db.commit()
    await revoke_all_refresh_tokens(db, user.id)
