from datetime import datetime, timezone

from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from .database import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        CheckConstraint("email IS NOT NULL OR phone IS NOT NULL", name="ck_users_email_or_phone"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    full_name: Mapped[str] = mapped_column(String(120))
    username: Mapped[str] = mapped_column(String(40), unique=True, index=True)
    email: Mapped[str | None] = mapped_column(String(255), unique=True, index=True, nullable=True)
    phone: Mapped[str | None] = mapped_column(String(32), unique=True, index=True, nullable=True)
    phone_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    password_hash: Mapped[str] = mapped_column(String(255), default="")

    # One account can be a rider, a driver, or both.
    is_rider: Mapped[bool] = mapped_column(Boolean, default=True)
    is_driver: Mapped[bool] = mapped_column(Boolean, default=False)
    driving_license: Mapped[str | None] = mapped_column(String(64), nullable=True)

    # v2.0 profile, safety & reliability fields
    preferred_lang: Mapped[str] = mapped_column(String(8), default="en")
    gender: Mapped[str | None] = mapped_column(String(16), nullable=True)
    gender_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    avatar_url: Mapped[str | None] = mapped_column(String(300), nullable=True)
    completion_rate: Mapped[float] = mapped_column(Float, default=1.0)
    consecutive_late_cancels: Mapped[int] = mapped_column(Integer, default=0)
    cooldown_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    is_admin: Mapped[bool] = mapped_column(Boolean, default=False)
    permissions: Mapped[list[str]] = mapped_column(JSON, default=list)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class ContactMessage(Base):
    __tablename__ = "contact_messages"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str] = mapped_column(String(255))
    message: Mapped[str] = mapped_column(Text)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


# ----------------------------------------------------------------------------
# Auth, Tokens & WebSocket Tickets (v2.0)
# ----------------------------------------------------------------------------


class OtpCode(Base):
    """One-time password codes for Phone OTP login, signup, phone verification, and password reset."""

    __tablename__ = "otp_codes"

    id: Mapped[int] = mapped_column(primary_key=True)
    phone: Mapped[str] = mapped_column(String(32), index=True)
    # login | register | reset_password | verify_phone
    purpose: Mapped[str] = mapped_column(String(24), default="login", index=True)
    code_hash: Mapped[str] = mapped_column(String(255))
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    max_attempts: Mapped[int] = mapped_column(Integer, default=5)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class RefreshToken(Base):
    """Rotating refresh tokens for Web SPA and Mobile clients."""

    __tablename__ = "refresh_tokens"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    token_hash: Mapped[str] = mapped_column(String(128), unique=True, index=True)
    family_id: Mapped[str] = mapped_column(String(64), index=True)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class WsTicket(Base):
    """Short-lived (30s) single-use opaque ticket for WebSocket authentication."""

    __tablename__ = "ws_tickets"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    ticket: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


# ----------------------------------------------------------------------------
# Bidding and rides
# ----------------------------------------------------------------------------


class DriverVehicle(Base):
    """The vehicle a driver bids with. One per driver."""

    __tablename__ = "driver_vehicles"

    id: Mapped[int] = mapped_column(primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    category: Mapped[str] = mapped_column(String(32))
    plate: Mapped[str] = mapped_column(String(32))
    model: Mapped[str | None] = mapped_column(String(80), nullable=True)
    seats: Mapped[int] = mapped_column(Integer)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class Corridor(Base):
    """A route corridor a driver likes to travel: the pool is filtered to requests along it."""

    __tablename__ = "corridors"

    id: Mapped[int] = mapped_column(primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    name: Mapped[str] = mapped_column(String(80))
    origin_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    origin_lat: Mapped[float] = mapped_column(Float)
    origin_lng: Mapped[float] = mapped_column(Float)
    dest_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    dest_lat: Mapped[float] = mapped_column(Float)
    dest_lng: Mapped[float] = mapped_column(Float)
    # optional waypoints [[lat, lng], ...] between origin and destination, for highways that bend
    via: Mapped[list | None] = mapped_column(JSON, nullable=True)
    width_km: Mapped[float] = mapped_column(Float, default=15.0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class RideRequest(Base):
    """A passenger's request in the Passenger Pool."""

    __tablename__ = "ride_requests"

    id: Mapped[int] = mapped_column(primary_key=True)
    passenger_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    category: Mapped[str] = mapped_column(String(32), index=True)
    seats: Mapped[int] = mapped_column(Integer, default=1)
    pickup_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    pickup_lat: Mapped[float] = mapped_column(Float)
    pickup_lng: Mapped[float] = mapped_column(Float)
    drop_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    drop_lat: Mapped[float] = mapped_column(Float)
    drop_lng: Mapped[float] = mapped_column(Float)
    distance_km: Mapped[float] = mapped_column(Float)
    offered_fare: Mapped[int] = mapped_column(Integer)
    suggested_fare: Mapped[int] = mapped_column(Integer)
    pickup_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    # v2.0 trip mode, comfort, routing, payment & quorum pool fields
    # shared | private_full
    trip_mode: Mapped[str] = mapped_column(String(16), default="shared", index=True)
    # none | small | medium | large
    luggage: Mapped[str] = mapped_column(String(16), default="none")
    ac_preferred: Mapped[bool] = mapped_column(Boolean, default=True)
    # any | women_only | family_only
    pool_preference: Mapped[str] = mapped_column(String(16), default="any")
    route_polyline: Mapped[list | None] = mapped_column(JSON, nullable=True)
    eta_minutes: Mapped[float | None] = mapped_column(Float, nullable=True)
    # cash | online
    payment_method: Mapped[str] = mapped_column(String(16), default="cash")
    is_quorum_pool: Mapped[bool] = mapped_column(Boolean, default=False)
    seat_bid_amount: Mapped[int | None] = mapped_column(Integer, nullable=True)

    # open | matched | cancelled | expired
    status: Mapped[str] = mapped_column(String(16), default="open", index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    matched_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Bid(Base):
    """A driver's answer to a request: an accepted offer or a counter-bid."""

    __tablename__ = "bids"

    id: Mapped[int] = mapped_column(primary_key=True)
    request_id: Mapped[int] = mapped_column(ForeignKey("ride_requests.id"), index=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    amount: Mapped[int] = mapped_column(Integer)
    # pending | accepted | rejected | withdrawn | superseded | expired
    status: Mapped[str] = mapped_column(String(16), default="pending", index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Ride(Base):
    """One vehicle journey. Created by the first confirmed booking; later bookings may join it."""

    __tablename__ = "rides"
    __table_args__ = (
        # A driver may hold several waiting (scheduled) rides, but only ONE can be in progress
        # (this also guards against races when two rides are started at once).
        Index(
            "uq_one_running_ride_per_driver",
            "driver_id",
            unique=True,
            postgresql_where=text("status = 'in_progress'"),
            sqlite_where=text("status = 'in_progress'"),
        ),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    category: Mapped[str] = mapped_column(String(32))
    seats_capacity: Mapped[int] = mapped_column(Integer)
    # open (taking bookings, not moving yet) | in_progress | completed | cancelled
    status: Mapped[str] = mapped_column(String(16), default="open")
    # v2.0 private lock, route polyline & quorum pool
    is_locked: Mapped[bool] = mapped_column(Boolean, default=False)
    route_polyline: Mapped[list | None] = mapped_column(JSON, nullable=True)
    quorum_min_seats: Mapped[int | None] = mapped_column(Integer, nullable=True)
    quorum_met: Mapped[bool] = mapped_column(Boolean, default=True)
    # Planned start: the pickup time of the booking that created the ride, or its creation time (as soon as possible)
    starts_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    odometer_km: Mapped[float] = mapped_column(Float, default=0.0)
    last_lat: Mapped[float | None] = mapped_column(Float, nullable=True)
    last_lng: Mapped[float | None] = mapped_column(Float, nullable=True)
    last_ping_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Booking(Base):
    """A confirmed passenger on a ride, with the price agreed through bidding."""

    __tablename__ = "bookings"

    id: Mapped[int] = mapped_column(primary_key=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.id"), index=True)
    request_id: Mapped[int] = mapped_column(ForeignKey("ride_requests.id"), unique=True)
    passenger_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    bid_id: Mapped[int | None] = mapped_column(ForeignKey("bids.id"), nullable=True)
    seats: Mapped[int] = mapped_column(Integer, default=1)
    agreed_fare: Mapped[int] = mapped_column(Integer)
    contracted_km: Mapped[float] = mapped_column(Float)
    pickup_lat: Mapped[float] = mapped_column(Float)
    pickup_lng: Mapped[float] = mapped_column(Float)
    drop_lat: Mapped[float] = mapped_column(Float)
    drop_lng: Mapped[float] = mapped_column(Float)
    # True when this booking joined a ride that already existed
    joined_ongoing: Mapped[bool] = mapped_column(Boolean, default=False)
    # Requested pickup time (None = as soon as possible) and when the reminder was sent
    pickup_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    reminded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    # confirmed (waiting for pickup) | onboard | completed | cancelled
    status: Mapped[str] = mapped_column(String(16), default="confirmed", index=True)
    board_km: Mapped[float | None] = mapped_column(Float, nullable=True)
    alight_km: Mapped[float | None] = mapped_column(Float, nullable=True)
    board_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    alight_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    final_fare: Mapped[int | None] = mapped_column(Integer, nullable=True)
    fare_detail: Mapped[dict | None] = mapped_column(JSON, nullable=True)

    # v2.0 PIN, share token, payment/commission, and 1D polyline projection
    pickup_pin: Mapped[str | None] = mapped_column(String(8), nullable=True)
    pin_verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    share_token: Mapped[str | None] = mapped_column(String(64), unique=True, index=True, nullable=True)
    payment_method: Mapped[str] = mapped_column(String(16), default="cash")
    payment_status: Mapped[str] = mapped_column(String(24), default="unpaid")
    platform_commission: Mapped[int | None] = mapped_column(Integer, nullable=True)
    driver_net: Mapped[int | None] = mapped_column(Integer, nullable=True)
    rider_wallet_credit: Mapped[int] = mapped_column(Integer, default=0)
    proj_start_km: Mapped[float | None] = mapped_column(Float, nullable=True)
    proj_end_km: Mapped[float | None] = mapped_column(Float, nullable=True)

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class Rating(Base):
    """One person's rating of the other after a completed trip."""

    __tablename__ = "ratings"
    __table_args__ = (
        UniqueConstraint("booking_id", "rater_id", name="uq_one_rating_per_rater_per_booking"),
        CheckConstraint("stars BETWEEN 1 AND 5", name="ck_rating_stars"),
        Index("ix_ratings_ratee", "ratee_id", "ratee_role"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int] = mapped_column(ForeignKey("bookings.id"), index=True)
    ride_id: Mapped[int] = mapped_column(ForeignKey("rides.id"), index=True)
    rater_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    ratee_id: Mapped[int] = mapped_column(ForeignKey("users.id"))
    # which side of the trip the rated person was on: driver | passenger
    ratee_role: Mapped[str] = mapped_column(String(16))
    stars: Mapped[int] = mapped_column(Integer)
    comment: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # moderation: a hidden rating does not count and is not shown
    is_hidden: Mapped[bool] = mapped_column(Boolean, default=False, index=True)
    hidden_reason: Mapped[str | None] = mapped_column(String(200), nullable=True)
    hidden_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    hidden_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class DriverVerification(Base):
    """Driver licence and vehicle document verification submission. One row per driver."""

    __tablename__ = "driver_verifications"

    id: Mapped[int] = mapped_column(primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    license_number: Mapped[str] = mapped_column(String(64), unique=True)
    license_expiry: Mapped[str | None] = mapped_column(String(32), nullable=True)
    nid_number: Mapped[str | None] = mapped_column(String(64), unique=True, nullable=True)
    license_doc_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    license_doc_path: Mapped[str | None] = mapped_column(String(300), nullable=True)
    license_doc_data: Mapped[str | None] = mapped_column(Text, nullable=True)
    vehicle_doc_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    vehicle_doc_path: Mapped[str | None] = mapped_column(String(300), nullable=True)
    vehicle_doc_data: Mapped[str | None] = mapped_column(Text, nullable=True)
    # pending | approved | rejected
    status: Mapped[str] = mapped_column(String(16), default="pending", index=True)
    admin_note: Mapped[str | None] = mapped_column(String(300), nullable=True)
    reviewed_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    submitted_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


# ----------------------------------------------------------------------------
# v2.0 Operations, Rentals, Safety, Finance, Pricing & Disputes
# ----------------------------------------------------------------------------


class RentalBooking(Base):
    """Rent-a-Car booking with fixed upfront quote, driver claim, and admin fallback."""

    __tablename__ = "rental_bookings"

    id: Mapped[int] = mapped_column(primary_key=True)
    rider_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    driver_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True, index=True)
    category: Mapped[str] = mapped_column(String(32), index=True)
    pickup_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    pickup_lat: Mapped[float] = mapped_column(Float)
    pickup_lng: Mapped[float] = mapped_column(Float)
    dest_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    dest_lat: Mapped[float | None] = mapped_column(Float, nullable=True)
    dest_lng: Mapped[float | None] = mapped_column(Float, nullable=True)
    start_date: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    days: Mapped[int] = mapped_column(Integer, default=1)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    quoted_fare: Mapped[int] = mapped_column(Integer)
    fuel_included: Mapped[bool] = mapped_column(Boolean, default=False)
    included_km_per_day: Mapped[int] = mapped_column(Integer, default=200)
    included_hours_per_day: Mapped[int] = mapped_column(Integer, default=10)
    extra_km_rate: Mapped[int] = mapped_column(Integer, default=30)
    overtime_hour_rate: Mapped[int] = mapped_column(Integer, default=300)
    night_halt_allowance: Mapped[int] = mapped_column(Integer, default=600)
    payment_method: Mapped[str] = mapped_column(String(16), default="cash")
    payment_status: Mapped[str] = mapped_column(String(24), default="unpaid")
    # pending | assigned | confirmed | active | completed | cancelled
    status: Mapped[str] = mapped_column(String(24), default="pending", index=True)
    escalated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    claimed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class ChatMessage(Base):
    """Per-booking real-time chat message between rider and driver."""

    __tablename__ = "chat_messages"

    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int] = mapped_column(ForeignKey("bookings.id"), index=True)
    sender_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    body: Mapped[str] = mapped_column(String(1000))
    is_quick_reply: Mapped[bool] = mapped_column(Boolean, default=False)
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class SosAlert(Base):
    """Emergency SOS alert triggered during an active booking/ride."""

    __tablename__ = "sos_alerts"

    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int | None] = mapped_column(ForeignKey("bookings.id"), nullable=True, index=True)
    ride_id: Mapped[int | None] = mapped_column(ForeignKey("rides.id"), nullable=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    lat: Mapped[float | None] = mapped_column(Float, nullable=True)
    lng: Mapped[float | None] = mapped_column(Float, nullable=True)
    note: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # active | acknowledged | resolved
    status: Mapped[str] = mapped_column(String(24), default="active", index=True)
    acknowledged_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    acknowledged_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    resolved_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    resolution_note: Mapped[str | None] = mapped_column(String(500), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class SavedPlace(Base):
    """A user's saved frequent places (Home, Work, etc.)."""

    __tablename__ = "saved_places"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    label: Mapped[str] = mapped_column(String(64))
    name: Mapped[str] = mapped_column(String(160))
    lat: Mapped[float] = mapped_column(Float)
    lng: Mapped[float] = mapped_column(Float)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class DriverWallet(Base):
    """Driver earnings and unpaid cash commission ledger."""

    __tablename__ = "driver_wallets"

    id: Mapped[int] = mapped_column(primary_key=True)
    driver_id: Mapped[int] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    balance: Mapped[int] = mapped_column(Integer, default=0)
    credit_limit: Mapped[int] = mapped_column(Integer, default=-1500)
    total_earned: Mapped[int] = mapped_column(Integer, default=0)
    total_commission_paid: Mapped[int] = mapped_column(Integer, default=0)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class RiderWallet(Base):
    """Rider wallet for instant split-fare refund credits and trip payments."""

    __tablename__ = "rider_wallets"

    id: Mapped[int] = mapped_column(primary_key=True)
    rider_id: Mapped[int] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    balance: Mapped[int] = mapped_column(Integer, default=0)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class Transaction(Base):
    """Idempotent financial ledger entry for rides, rentals, commissions, top-ups, and payouts."""

    __tablename__ = "transactions"

    id: Mapped[int] = mapped_column(primary_key=True)
    idempotency_key: Mapped[str] = mapped_column(String(128), unique=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    booking_id: Mapped[int | None] = mapped_column(ForeignKey("bookings.id"), nullable=True, index=True)
    rental_id: Mapped[int | None] = mapped_column(ForeignKey("rental_bookings.id"), nullable=True, index=True)
    # driver | rider | platform
    wallet_type: Mapped[str] = mapped_column(String(16), default="driver")
    # ride_online_credit | ride_cash_commission | wallet_topup | payout_request | payout_completed | rider_split_refund | rental_payment
    tx_type: Mapped[str] = mapped_column(String(32), index=True)
    amount: Mapped[int] = mapped_column(Integer)
    balance_after: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # cash | sslcommerz | bkash | internal
    gateway: Mapped[str | None] = mapped_column(String(32), nullable=True)
    gateway_ref: Mapped[str | None] = mapped_column(String(128), nullable=True)
    # pending | completed | failed | rejected
    status: Mapped[str] = mapped_column(String(24), default="completed", index=True)
    meta: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class Notification(Base):
    """Persistent user notifications (paired with WebSocket push)."""

    __tablename__ = "notifications"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    kind: Mapped[str] = mapped_column(String(40), index=True)
    title: Mapped[str] = mapped_column(String(160))
    body: Mapped[str] = mapped_column(String(500))
    data: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FareConfig(Base):
    """DB-backed vehicle rate card, commission %, multi-stop bonus %, and surge caps."""

    __tablename__ = "fare_configs"

    id: Mapped[int] = mapped_column(primary_key=True)
    category: Mapped[str] = mapped_column(String(32), unique=True, index=True)
    label: Mapped[str] = mapped_column(String(80))
    examples: Mapped[str] = mapped_column(String(120), default="")
    seats_min: Mapped[int] = mapped_column(Integer)
    seats_max: Mapped[int] = mapped_column(Integer)
    fuel_min: Mapped[float] = mapped_column(Float)
    fuel_max: Mapped[float] = mapped_column(Float)
    fare_min: Mapped[float] = mapped_column(Float)
    fare_max: Mapped[float] = mapped_column(Float)
    rent_min: Mapped[int] = mapped_column(Integer)
    rent_max: Mapped[int] = mapped_column(Integer)
    commission_pct: Mapped[float] = mapped_column(Float, default=10.0)
    credit_limit: Mapped[int] = mapped_column(Integer, default=-1500)
    bonus_2_pct: Mapped[float] = mapped_column(Float, default=15.0)
    bonus_3plus_pct: Mapped[float] = mapped_column(Float, default=20.0)
    surge_cap_normal: Mapped[float] = mapped_column(Float, default=1.75)
    surge_cap_eid: Mapped[float] = mapped_column(Float, default=2.25)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class PricingOverride(Base):
    """Admin live pricing override (emergency flood/hartal, corridor boost, or custom Eid date)."""

    __tablename__ = "pricing_overrides"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    # nationwide | corridor | eid_date
    scope: Mapped[str] = mapped_column(String(32), default="nationwide", index=True)
    corridor_origin: Mapped[str | None] = mapped_column(String(80), nullable=True)
    corridor_dest: Mapped[str | None] = mapped_column(String(80), nullable=True)
    delta: Mapped[float] = mapped_column(Float, default=0.0)
    starts_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    ends_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    created_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class Dispute(Base):
    """Rider/Driver trip dispute or automated cash-collusion telemetry flag."""

    __tablename__ = "disputes"

    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int | None] = mapped_column(ForeignKey("bookings.id"), nullable=True, index=True)
    rental_id: Mapped[int | None] = mapped_column(ForeignKey("rental_bookings.id"), nullable=True, index=True)
    reporter_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    against_user_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True, index=True)
    # fare | safety | lost_item | behavior | collusion_flag | other
    category: Mapped[str] = mapped_column(String(32), index=True)
    description: Mapped[str] = mapped_column(Text)
    # open | investigating | resolved | dismissed
    status: Mapped[str] = mapped_column(String(24), default="open", index=True)
    resolution_note: Mapped[str | None] = mapped_column(Text, nullable=True)
    resolved_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
