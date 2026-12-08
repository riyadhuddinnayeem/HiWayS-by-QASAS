import re
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from .security import MAX_PASSWORD_BYTES
from .services.scheduling import to_utc

USERNAME_RE = re.compile(r"^[a-z0-9_.]{3,30}$")
Role = Literal["rider", "driver"]


def _check_password(value: str) -> str:
    if len(value.encode("utf-8")) > MAX_PASSWORD_BYTES:
        raise ValueError("Password is too long (72 bytes maximum)")
    return value


class RegisterIn(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    username: str
    email: EmailStr
    phone: str | None = Field(default=None, max_length=32)
    password: str = Field(min_length=6)
    roles: list[Role] = Field(min_length=1)
    driving_license: str | None = Field(default=None, max_length=64)  # optional for now

    @field_validator("username")
    @classmethod
    def _username(cls, v: str) -> str:
        v = v.strip().lower()
        if not USERNAME_RE.match(v):
            raise ValueError("Username must be 3-30 characters: letters, numbers, dot or underscore")
        return v

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        return v.strip().lower()

    @field_validator("password")
    @classmethod
    def _pw(cls, v: str) -> str:
        return _check_password(v)


class LoginIn(BaseModel):
    identifier: str = Field(min_length=1, description="Username or email")
    password: str = Field(min_length=1)


class ProfileUpdateIn(BaseModel):
    full_name: str | None = Field(default=None, min_length=2, max_length=120)
    phone: str | None = Field(default=None, max_length=32)
    driving_license: str | None = Field(default=None, max_length=64)
    preferred_lang: Literal["en", "bn"] | None = None
    gender: Literal["male", "female", "other"] | None = None
    avatar_url: str | None = Field(default=None, max_length=300)
    is_rider: bool | None = None
    is_driver: bool | None = None


class PasswordChangeIn(BaseModel):
    current_password: str
    new_password: str = Field(min_length=6)

    @field_validator("new_password")
    @classmethod
    def _pw(cls, v: str) -> str:
        return _check_password(v)


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    full_name: str
    username: str
    email: str | None = None
    phone: str | None = None
    phone_verified: bool = False
    is_rider: bool
    is_driver: bool
    driving_license: str | None = None
    preferred_lang: str = "en"
    gender: str | None = None
    gender_verified: bool = False
    avatar_url: str | None = None
    completion_rate: float = 1.0
    consecutive_late_cancels: int = 0
    cooldown_until: datetime | None = None
    is_admin: bool
    permissions: list[str]
    is_active: bool
    created_at: datetime


class TokenOut(BaseModel):
    access_token: str
    refresh_token: str | None = None
    token_type: str = "bearer"
    user: UserOut


class OtpSendIn(BaseModel):
    phone: str = Field(min_length=8, max_length=24)
    purpose: Literal["login", "register", "reset_password", "verify_phone"] = "login"


class OtpVerifyIn(BaseModel):
    phone: str = Field(min_length=8, max_length=24)
    code: str = Field(min_length=4, max_length=8)
    purpose: Literal["login", "register", "reset_password", "verify_phone"] = "login"
    full_name: str | None = Field(default=None, min_length=2, max_length=120)
    roles: list[Role] | None = None


class ForgotPasswordIn(BaseModel):
    phone: str = Field(min_length=8, max_length=24)


class ResetPasswordIn(BaseModel):
    phone: str = Field(min_length=8, max_length=24)
    code: str = Field(min_length=4, max_length=8)
    new_password: str = Field(min_length=6)

    @field_validator("new_password")
    @classmethod
    def _pw(cls, v: str) -> str:
        return _check_password(v)


class RefreshTokenIn(BaseModel):
    refresh_token: str = Field(min_length=10)


class ContactIn(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    email: EmailStr
    message: str = Field(min_length=5, max_length=4000)


class ContactOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    email: str
    message: str
    is_read: bool
    created_at: datetime


class AdminCreateIn(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    username: str
    email: EmailStr
    password: str = Field(min_length=6)
    permissions: list[str] = Field(default_factory=list)

    @field_validator("username")
    @classmethod
    def _username(cls, v: str) -> str:
        v = v.strip().lower()
        if not USERNAME_RE.match(v):
            raise ValueError("Username must be 3-30 characters: letters, numbers, dot or underscore")
        return v

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        return v.strip().lower()

    @field_validator("password")
    @classmethod
    def _pw(cls, v: str) -> str:
        return _check_password(v)


class AdminRoleIn(BaseModel):
    is_admin: bool
    permissions: list[str] = Field(default_factory=list)


class AdminUserUpdateIn(BaseModel):
    is_active: bool | None = None
    is_rider: bool | None = None
    is_driver: bool | None = None


class MessageUpdateIn(BaseModel):
    is_read: bool


class FareEstimateIn(BaseModel):
    category: str
    distance_km: float = Field(gt=0, le=3000)
    duration_min: float | None = Field(default=None, ge=0, le=7200)


class SplitPassengerIn(BaseModel):
    id: str
    board: int = Field(ge=0)
    alight: int = Field(ge=1)


class FareSplitIn(BaseModel):
    category: str
    segments_km: list[float] = Field(min_length=1)
    passengers: list[SplitPassengerIn] = Field(min_length=1)
    segment_delay_min: list[float] | None = None


class OvershootIn(BaseModel):
    category: str
    contracted_km: float = Field(gt=0)
    extra_km: float = Field(ge=0)
    extra_min: float = Field(ge=0)


# ---------------------------------------------------------------------------
# Bidding and rides
# ---------------------------------------------------------------------------
from typing import Annotated  # noqa: E402

Lat = Annotated[float, Field(ge=-90, le=90)]
Lng = Annotated[float, Field(ge=-180, le=180)]
FARE_STEP = 5


def _money(value: int) -> int:
    if value % FARE_STEP:
        raise ValueError(f"Fares are in steps of {FARE_STEP} BDT")
    return value


class PlaceIn(BaseModel):
    name: str | None = Field(default=None, max_length=120)
    lat: Lat
    lng: Lng


class VehicleIn(BaseModel):
    category: str
    plate: str = Field(min_length=3, max_length=32)
    model: str | None = Field(default=None, max_length=80)
    seats: int | None = Field(default=None, ge=1, le=60, description="Passenger seats; defaults to the category maximum")


class CorridorIn(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    origin: PlaceIn
    destination: PlaceIn
    via: list[PlaceIn] = Field(default_factory=list, max_length=10, description="Waypoints in travel order, for roads that bend")
    width_km: float = Field(default=15.0, ge=1, le=100)


class RideRequestIn(BaseModel):
    category: str
    seats: int = Field(default=1, ge=1, le=60)
    pickup: PlaceIn
    dropoff: PlaceIn
    offered_fare: int = Field(gt=0, le=1_000_000)
    distance_km: float | None = Field(default=None, gt=0, le=3000, description="Routed distance if the app has one")
    pickup_time: datetime | None = Field(default=None, description="Leave empty for as soon as possible. A time without a zone is Bangladesh time")
    expires_in_minutes: int | None = Field(default=None, ge=5, le=1440)
    trip_mode: Literal["shared", "private_full"] = "shared"
    luggage: Literal["none", "small", "medium", "large"] = "none"
    ac_preferred: bool = True
    pool_preference: Literal["any", "women_only", "family_only"] = "any"
    payment_method: Literal["cash", "online", "bkash", "sslcommerz"] = "cash"
    is_quorum_pool: bool = False
    seat_bid_amount: int | None = Field(default=None, gt=0, le=100_000)

    @field_validator("offered_fare")
    @classmethod
    def _fare(cls, v: int) -> int:
        return _money(v)

    @field_validator("seat_bid_amount")
    @classmethod
    def _seat_bid(cls, v: int | None) -> int | None:
        return _money(v) if v is not None else None

    @field_validator("pickup_time")
    @classmethod
    def _pickup(cls, v: datetime | None) -> datetime | None:
        return to_utc(v) if v else None  # a time without a zone is Bangladesh time


class PickupPinIn(BaseModel):
    pin: str | None = Field(default=None, min_length=4, max_length=8)
    pickup_pin: str | None = Field(default=None, min_length=4, max_length=8)


class CounterIn(BaseModel):
    amount: int = Field(gt=0, le=1_000_000)

    @field_validator("amount")
    @classmethod
    def _amount(cls, v: int) -> int:
        return _money(v)


class LocationIn(BaseModel):
    lat: Lat
    lng: Lng


class DropoffIn(BaseModel):
    lat: Lat | None = None
    lng: Lng | None = None


# ---------------------------------------------------------------------------
# Ratings
# ---------------------------------------------------------------------------
_CONTROL = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")


class RatingIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    stars: int = Field(ge=1, le=5, strict=True, description="1 (poor) to 5 (excellent)")
    comment: str | None = Field(default=None, max_length=500)

    @field_validator("comment")
    @classmethod
    def _comment(cls, v: str | None) -> str | None:
        if v is None:
            return None
        v = _CONTROL.sub("", v).strip()
        return v or None  # an empty comment is no comment


class RatingVisibilityIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    hidden: bool
    reason: str | None = Field(default=None, max_length=200)

    @field_validator("reason")
    @classmethod
    def _reason(cls, v: str | None) -> str | None:
        return (v or "").strip() or None


# ---------------------------------------------------------------------------
# Driver verification
# ---------------------------------------------------------------------------
MAX_DOC_CHARS = 900_000  # ~650 KB file encoded as base64 data URL
_DATA_URL_RE = re.compile(r"^data:(image/(png|jpeg|jpg|webp)|application/pdf);base64,[A-Za-z0-9+/=\s]+$")


def _clean_doc_data(v: str | None) -> str | None:
    if v is None:
        return None
    v = v.strip()
    if not v:
        return None
    if len(v) > MAX_DOC_CHARS:
        raise ValueError("Document file is too large (maximum 600 KB)")
    if not _DATA_URL_RE.match(v):
        raise ValueError("Document must be a PNG, JPEG, WebP image or PDF data URL")
    return v


class VerificationSubmitIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    license_number: str = Field(min_length=4, max_length=64)
    license_expiry: str | None = Field(default=None, max_length=32)
    nid_number: str | None = Field(default=None, max_length=64)
    license_doc_name: str | None = Field(default=None, max_length=120)
    license_doc_data: str | None = Field(default=None)
    vehicle_doc_name: str | None = Field(default=None, max_length=120)
    vehicle_doc_data: str | None = Field(default=None)

    @field_validator("license_number")
    @classmethod
    def _lic(cls, v: str) -> str:
        v = _CONTROL.sub("", v).strip()
        if len(v) < 4:
            raise ValueError("Enter a valid driving licence number (at least 4 characters)")
        return v

    @field_validator("license_expiry", "nid_number", "license_doc_name", "vehicle_doc_name")
    @classmethod
    def _opt_str(cls, v: str | None) -> str | None:
        if v is None:
            return None
        return _CONTROL.sub("", v).strip() or None

    @field_validator("license_doc_data", "vehicle_doc_data")
    @classmethod
    def _doc(cls, v: str | None) -> str | None:
        return _clean_doc_data(v)


class VerificationDecisionIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: Literal["approved", "rejected"]
    admin_note: str | None = Field(default=None, max_length=300)

    @field_validator("admin_note")
    @classmethod
    def _note(cls, v: str | None) -> str | None:
        return _CONTROL.sub("", v or "").strip() or None


class RoutePointIn(BaseModel):
    lat: Lat
    lng: Lng


class RoutePreviewIn(BaseModel):
    pickup: RoutePointIn
    dropoff: RoutePointIn
    waypoints: list[RoutePointIn] = Field(default_factory=list, max_length=8)
    pickup_time: datetime | None = None
    alternatives: int = Field(default=3, ge=1, le=3)


class RideRouteUpdateIn(BaseModel):
    polyline: list[list[float]] = Field(min_length=2, max_length=5000)
    distance_km: float | None = Field(default=None, gt=0, le=3000)
    duration_min: float | None = Field(default=None, gt=0, le=7200)
    summary: str | None = Field(default=None, max_length=160)
    route_index: int = Field(default=0, ge=0, le=5)
