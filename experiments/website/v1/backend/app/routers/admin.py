from datetime import datetime, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db, with_row_lock
from ..deps import get_current_admin, require_permission
from ..models import (
    ContactMessage,
    Dispute,
    DriverVehicle,
    DriverVerification,
    DriverWallet,
    FareConfig,
    PricingOverride,
    RentalBooking,
    Ride,
    SosAlert,
    Transaction,
    User,
)
from ..permissions import ALL_PERMISSIONS, PERMISSIONS
from ..schemas import (
    AdminCreateIn,
    AdminRoleIn,
    AdminUserUpdateIn,
    ContactOut,
    MessageUpdateIn,
    UserOut,
    VerificationDecisionIn,
)
from ..security import hash_password
from ..services.fare import RATE_CARDS
from ..services.payments import (
    driver_wallet_summary,
    get_or_create_driver_wallet,
    get_or_create_rider_wallet,
    transaction_out,
)
from ..services.realtime import manager
from ..services.serialize import aware, first_name, now, ride_out, vehicle_out, verification_out
from .disputes import dispute_out
from .rentals import rental_out
from .safety import sos_out

router = APIRouter(prefix="/api/admin", tags=["admin"])


def _clean_permissions(perms: list[str]) -> list[str]:
    unknown = [p for p in perms if p not in PERMISSIONS]
    if unknown:
        raise HTTPException(422, f"Unknown permission: {', '.join(unknown)}")
    return [p for p in ALL_PERMISSIONS if p in perms]  # stable order, no duplicates


@router.get("/permissions")
async def list_permissions(_: User = Depends(get_current_admin)):
    return [{"code": code, "label": label} for code, label in PERMISSIONS.items()]


@router.get("/stats")
async def stats(_: User = Depends(require_permission("view_reports")), db: AsyncSession = Depends(get_db)):
    async def count(*conds):
        return await db.scalar(select(func.count()).select_from(User).where(*conds)) or 0

    now = datetime.now(timezone.utc)
    week_start = (now - timedelta(days=6)).replace(hour=0, minute=0, second=0, microsecond=0)
    recent = (await db.scalars(select(User.created_at).where(User.created_at >= week_start))).all()
    per_day: dict[str, int] = {(week_start + timedelta(days=i)).date().isoformat(): 0 for i in range(7)}
    for created in recent:
        if created.tzinfo is None:
            created = created.replace(tzinfo=timezone.utc)
        key = created.astimezone(timezone.utc).date().isoformat()
        if key in per_day:
            per_day[key] += 1

    messages_total = await db.scalar(select(func.count()).select_from(ContactMessage)) or 0
    messages_unread = await db.scalar(select(func.count()).select_from(ContactMessage).where(ContactMessage.is_read.is_(False))) or 0
    verifications_pending = (
        await db.scalar(select(func.count()).select_from(DriverVerification).where(DriverVerification.status == "pending")) or 0
    )

    return {
        "users_total": await count(),
        "active_users": await count(User.is_active.is_(True)),
        "riders": await count(User.is_rider.is_(True)),
        "drivers": await count(User.is_driver.is_(True)),
        "both_roles": await count(User.is_rider.is_(True), User.is_driver.is_(True)),
        "admins": await count(User.is_admin.is_(True)),
        "messages_total": messages_total,
        "messages_unread": messages_unread,
        "verifications_pending": verifications_pending,
        "signups_last_7_days": [{"date": d, "count": c} for d, c in per_day.items()],
    }


@router.get("/users", response_model=list[UserOut])
async def list_users(
    q: str | None = None,
    role: str | None = Query(default=None, pattern="^(rider|driver|admin)$"),
    _: User = Depends(require_permission("manage_users")),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(User).order_by(User.created_at.desc()).limit(500)
    if q:
        like = f"%{q.strip().lower()}%"
        stmt = stmt.where(or_(func.lower(User.full_name).like(like), User.username.like(like), User.email.like(like)))
    if role == "rider":
        stmt = stmt.where(User.is_rider.is_(True))
    elif role == "driver":
        stmt = stmt.where(User.is_driver.is_(True))
    elif role == "admin":
        stmt = stmt.where(User.is_admin.is_(True))
    return (await db.scalars(stmt)).all()


@router.patch("/users/{user_id}", response_model=UserOut)
async def update_user(
    user_id: int,
    body: AdminUserUpdateIn,
    admin: User = Depends(require_permission("manage_users")),
    db: AsyncSession = Depends(get_db),
):
    user = await db.get(User, user_id)
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "User not found")
    data = body.model_dump(exclude_unset=True)
    if data.get("is_active") is False and user.id == admin.id:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "You cannot deactivate your own account")
    if not (data.get("is_rider", user.is_rider) or data.get("is_driver", user.is_driver)):
        raise HTTPException(422, "A user needs at least one role")
    for key, value in data.items():
        setattr(user, key, value)
    await db.commit()
    await db.refresh(user)
    return user


@router.get("/admins", response_model=list[UserOut])
async def list_admins(_: User = Depends(require_permission("manage_admins")), db: AsyncSession = Depends(get_db)):
    return (await db.scalars(select(User).where(User.is_admin.is_(True)).order_by(User.id))).all()


@router.post("/admins", response_model=UserOut, status_code=status.HTTP_201_CREATED)
async def create_admin(
    body: AdminCreateIn,
    _: User = Depends(require_permission("manage_admins")),
    db: AsyncSession = Depends(get_db),
):
    perms = _clean_permissions(body.permissions)
    existing = await db.scalar(select(User).where(or_(User.username == body.username, User.email == body.email)))
    if existing:
        raise HTTPException(status.HTTP_409_CONFLICT, "Username or email is already registered")
    user = User(
        full_name=body.full_name.strip(),
        username=body.username,
        email=body.email,
        password_hash=hash_password(body.password),
        is_rider=False,
        is_driver=False,
        is_admin=True,
        permissions=perms,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)
    return user


@router.put("/users/{user_id}/admin", response_model=UserOut)
async def set_admin_role(
    user_id: int,
    body: AdminRoleIn,
    admin: User = Depends(require_permission("manage_admins")),
    db: AsyncSession = Depends(get_db),
):
    """Promote a user to admin, demote an admin, or change an admin's permissions."""
    user = await db.get(User, user_id)
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "User not found")
    perms = _clean_permissions(body.permissions) if body.is_admin else []

    if user.id == admin.id and (not body.is_admin or "manage_admins" not in perms):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "You cannot remove your own admin-management access")

    if user.is_admin and (not body.is_admin or "manage_admins" not in perms):
        others = await db.scalar(
            select(func.count()).select_from(User).where(User.is_admin.is_(True), User.id != user.id, User.is_active.is_(True))
        )
        if not others:
            raise HTTPException(status.HTTP_400_BAD_REQUEST, "At least one admin must keep admin-management access")

    user.is_admin = body.is_admin
    user.permissions = perms
    await db.commit()
    await db.refresh(user)
    return user


@router.get("/messages", response_model=list[ContactOut])
async def list_messages(_: User = Depends(require_permission("manage_messages")), db: AsyncSession = Depends(get_db)):
    return (await db.scalars(select(ContactMessage).order_by(ContactMessage.created_at.desc()).limit(500))).all()


@router.patch("/messages/{message_id}", response_model=ContactOut)
async def update_message(
    message_id: int,
    body: MessageUpdateIn,
    _: User = Depends(require_permission("manage_messages")),
    db: AsyncSession = Depends(get_db),
):
    msg = await db.get(ContactMessage, message_id)
    if msg is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Message not found")
    msg.is_read = body.is_read
    await db.commit()
    await db.refresh(msg)
    return msg


def _admin_verification_row(v: DriverVerification, driver: User | None, vehicle: DriverVehicle | None) -> dict:
    data = verification_out(v, include_docs=True)
    return {
        **data,
        "driver": {
            "id": driver.id,
            "full_name": driver.full_name,
            "username": driver.username,
            "email": driver.email,
            "phone": driver.phone,
            "is_active": driver.is_active,
        }
        if driver
        else None,
        "vehicle": vehicle_out(vehicle),
    }


@router.get("/verifications")
async def list_verifications(
    status_filter: str | None = Query(default=None, alias="status", pattern="^(pending|approved|rejected)$"),
    _: User = Depends(require_permission("manage_users")),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(DriverVerification).order_by(DriverVerification.submitted_at.desc()).limit(500)
    if status_filter:
        stmt = stmt.where(DriverVerification.status == status_filter)
    rows = (await db.scalars(stmt)).all()
    driver_ids = [r.driver_id for r in rows]
    drivers = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(driver_ids or [0])))).all()}
    vehicles = {
        v.driver_id: v for v in (await db.scalars(select(DriverVehicle).where(DriverVehicle.driver_id.in_(driver_ids or [0])))).all()
    }
    return [_admin_verification_row(r, drivers.get(r.driver_id), vehicles.get(r.driver_id)) for r in rows]


@router.post("/verifications/{driver_id}/decision")
async def decide_verification(
    driver_id: int,
    body: VerificationDecisionIn,
    admin: User = Depends(require_permission("manage_users")),
    db: AsyncSession = Depends(get_db),
):
    v = await db.scalar(select(DriverVerification).where(DriverVerification.driver_id == driver_id))
    if v is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Driver verification not found")
    v.status = body.status
    v.admin_note = body.admin_note.strip() if body.admin_note else None
    v.reviewed_by = admin.id
    v.reviewed_at = now()
    await db.commit()
    await db.refresh(v)
    driver = await db.get(User, driver_id)
    vehicle = await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == driver_id))
    await manager.send(
        driver_id,
        "verification.decided",
        {"status": v.status, "admin_note": v.admin_note, "reviewed_at": v.reviewed_at.isoformat() if v.reviewed_at else None},
    )
    return _admin_verification_row(v, driver, vehicle)


# ----------------------------------------------------------------------------
# v2.0 Operations Endpoints (Live Ops, SOS, Rentals, Pricing, Finance, Disputes)
# ----------------------------------------------------------------------------


class AdminSosStatusIn(BaseModel):
    status: Literal["acknowledged", "resolved"]
    resolution_note: str | None = Field(default=None, max_length=500)


class AdminRentalAssignIn(BaseModel):
    driver_id: int


class AdminFareConfigIn(BaseModel):
    category: str = Field(min_length=2, max_length=32)
    label: str | None = Field(default=None, max_length=80)
    examples: str | None = Field(default=None, max_length=120)
    seats_min: int | None = Field(default=None, ge=1)
    seats_max: int | None = Field(default=None, ge=1)
    fuel_min: float | None = Field(default=None, gt=0)
    fuel_max: float | None = Field(default=None, gt=0)
    fare_min: float | None = Field(default=None, gt=0)
    fare_max: float | None = Field(default=None, gt=0)
    rent_min: int | None = Field(default=None, gt=0)
    rent_max: int | None = Field(default=None, gt=0)
    commission_pct: float | None = Field(default=None, ge=0, le=50)
    credit_limit: int | None = Field(default=None, le=0)
    bonus_2_pct: float | None = Field(default=None, ge=0, le=100)
    bonus_3plus_pct: float | None = Field(default=None, ge=0, le=100)
    surge_cap_normal: float | None = Field(default=None, ge=1.0, le=5.0)
    surge_cap_eid: float | None = Field(default=None, ge=1.0, le=5.0)


class AdminPricingOverrideIn(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    scope: Literal["nationwide", "corridor", "eid_date"] = "nationwide"
    corridor_origin: str | None = Field(default=None, max_length=80)
    corridor_dest: str | None = Field(default=None, max_length=80)
    delta: float = Field(ge=-0.5, le=2.0)
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    is_active: bool = True


class AdminPayoutDecisionIn(BaseModel):
    action: Literal["approve", "reject"] = "approve"
    gateway_ref: str | None = Field(default=None, max_length=128)
    note: str | None = Field(default=None, max_length=500)


class AdminDisputeResolveIn(BaseModel):
    status: Literal["investigating", "resolved", "dismissed"] = "resolved"
    resolution_note: str = Field(min_length=1, max_length=2000)


def _fare_config_out(c: FareConfig) -> dict:
    return {
        "id": c.id,
        "category": c.category,
        "label": c.label,
        "examples": c.examples,
        "seats_min": c.seats_min,
        "seats_max": c.seats_max,
        "fuel_min": c.fuel_min,
        "fuel_max": c.fuel_max,
        "fare_min": c.fare_min,
        "fare_max": c.fare_max,
        "rent_min": c.rent_min,
        "rent_max": c.rent_max,
        "commission_pct": c.commission_pct,
        "credit_limit": c.credit_limit,
        "bonus_2_pct": c.bonus_2_pct,
        "bonus_3plus_pct": c.bonus_3plus_pct,
        "surge_cap_normal": c.surge_cap_normal,
        "surge_cap_eid": c.surge_cap_eid,
        "updated_at": aware(c.updated_at),
    }


def _override_out(o: PricingOverride) -> dict:
    return {
        "id": o.id,
        "name": o.name,
        "scope": o.scope,
        "corridor_origin": o.corridor_origin,
        "corridor_dest": o.corridor_dest,
        "delta": o.delta,
        "starts_at": aware(o.starts_at),
        "ends_at": aware(o.ends_at),
        "is_active": o.is_active,
        "created_by": o.created_by,
        "created_at": aware(o.created_at),
    }


async def _ensure_fare_configs_seeded(db: AsyncSession) -> list[FareConfig]:
    rows = (await db.scalars(select(FareConfig).order_by(FareConfig.id.asc()))).all()
    if rows:
        return list(rows)
    for card in RATE_CARDS.values():
        db.add(
            FareConfig(
                category=card.key,
                label=card.label,
                examples=card.examples,
                seats_min=card.seats_min,
                seats_max=card.seats_max,
                fuel_min=card.fuel_min,
                fuel_max=card.fuel_max,
                fare_min=card.fare_min,
                fare_max=card.fare_max,
                rent_min=int(card.rent_min),
                rent_max=int(card.rent_max),
            )
        )
    await db.commit()
    return list((await db.scalars(select(FareConfig).order_by(FareConfig.id.asc()))).all())


@router.get("/live")
async def live_ops_board(
    _: User = Depends(require_permission("manage_rides")),
    db: AsyncSession = Depends(get_db),
):
    rides = (
        await db.scalars(
            select(Ride)
            .where(Ride.status.in_(("open", "in_progress")))
            .order_by(Ride.started_at.desc(), Ride.id.desc())
            .limit(200)
        )
    ).all()
    driver_ids = [r.driver_id for r in rides]
    drivers = (
        {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(driver_ids)))).all()}
        if driver_ids
        else {}
    )
    vehicles = (
        {
            v.driver_id: v
            for v in (await db.scalars(select(DriverVehicle).where(DriverVehicle.driver_id.in_(driver_ids)))).all()
        }
        if driver_ids
        else {}
    )
    active_rides = []
    for r in rides:
        d = drivers.get(r.driver_id)
        item = await ride_out(db, r)
        item["driver"] = {
            "id": r.driver_id,
            "first_name": first_name(d),
            "full_name": d.full_name if d else None,
            "phone": d.phone if d else None,
            "vehicle": vehicle_out(vehicles.get(r.driver_id)),
        }
        active_rides.append(item)

    sos_rows = (
        await db.scalars(
            select(SosAlert)
            .where(SosAlert.status.in_(("active", "acknowledged")))
            .order_by(SosAlert.created_at.desc(), SosAlert.id.desc())
            .limit(200)
        )
    ).all()
    reporter_ids = [s.user_id for s in sos_rows]
    reporters = (
        {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(reporter_ids)))).all()}
        if reporter_ids
        else {}
    )
    return {
        "active_rides": active_rides,
        "open_sos": [sos_out(s, reporters.get(s.user_id)) for s in sos_rows],
    }


@router.post("/sos/{sos_id}/status")
async def update_sos_status(
    sos_id: int,
    body: AdminSosStatusIn,
    admin: User = Depends(require_permission("manage_rides")),
    db: AsyncSession = Depends(get_db),
):
    alert = await db.get(SosAlert, sos_id)
    if alert is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "SOS alert not found")
    alert.status = body.status
    if body.status == "acknowledged":
        alert.acknowledged_by = admin.id
        alert.acknowledged_at = now()
    elif body.status == "resolved":
        if alert.acknowledged_by is None:
            alert.acknowledged_by = admin.id
            alert.acknowledged_at = now()
        alert.resolved_by = admin.id
        alert.resolved_at = now()
        alert.resolution_note = body.resolution_note.strip() if body.resolution_note else None
    await db.commit()
    await db.refresh(alert)

    reporter = await db.get(User, alert.user_id)
    payload = sos_out(alert, reporter)
    await manager.send(alert.user_id, "sos.updated", payload)
    return payload


@router.get("/rentals")
async def admin_list_rentals(
    status_filter: str | None = Query(
        default=None,
        alias="status",
        pattern="^(pending|assigned|confirmed|active|completed|cancelled)$",
    ),
    _: User = Depends(require_permission("manage_rides")),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(RentalBooking).order_by(RentalBooking.created_at.desc(), RentalBooking.id.desc()).limit(300)
    if status_filter:
        stmt = stmt.where(RentalBooking.status == status_filter)
    rows = (await db.scalars(stmt)).all()
    user_ids = {r.rider_id for r in rows} | {r.driver_id for r in rows if r.driver_id}
    users = (
        {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(user_ids)))).all()}
        if user_ids
        else {}
    )
    driver_ids = [r.driver_id for r in rows if r.driver_id]
    vehicles = (
        {
            v.driver_id: v
            for v in (await db.scalars(select(DriverVehicle).where(DriverVehicle.driver_id.in_(driver_ids)))).all()
        }
        if driver_ids
        else {}
    )
    return [
        rental_out(r, rider=users.get(r.rider_id), driver=users.get(r.driver_id), vehicle=vehicles.get(r.driver_id))
        for r in rows
    ]


@router.post("/rentals/{rental_id}/assign")
async def admin_assign_rental(
    rental_id: int,
    body: AdminRentalAssignIn,
    _: User = Depends(require_permission("manage_rides")),
    db: AsyncSession = Depends(get_db),
):
    rental = await db.scalar(with_row_lock(select(RentalBooking).where(RentalBooking.id == rental_id), db))
    if rental is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Rental booking not found")
    if rental.status in ("completed", "cancelled"):
        raise HTTPException(status.HTTP_409_CONFLICT, f"Cannot assign driver to rental in status '{rental.status}'")
    driver = await db.get(User, body.driver_id)
    if driver is None or not driver.is_driver:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Driver not found")

    rental.driver_id = driver.id
    rental.status = "assigned"
    rental.claimed_at = now()
    await db.commit()
    await db.refresh(rental)

    rider = await db.get(User, rental.rider_id)
    vehicle = await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == driver.id))
    payload = rental_out(rental, rider=rider, driver=driver, vehicle=vehicle)
    await manager.send_many([rental.rider_id, driver.id], "rental.assigned", payload)
    return payload


@router.get("/pricing/config")
async def admin_get_pricing_config(
    _: User = Depends(require_permission("manage_pricing")),
    db: AsyncSession = Depends(get_db),
):
    rows = await _ensure_fare_configs_seeded(db)
    return [_fare_config_out(c) for c in rows]


@router.put("/pricing/config")
async def admin_update_pricing_config(
    body: AdminFareConfigIn,
    _: User = Depends(require_permission("manage_pricing")),
    db: AsyncSession = Depends(get_db),
):
    await _ensure_fare_configs_seeded(db)
    cfg = await db.scalar(select(FareConfig).where(FareConfig.category == body.category))
    data = body.model_dump(exclude_unset=True)
    if cfg is None:
        card = RATE_CARDS.get(body.category)
        if card is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, f"Unknown category: {body.category}")
        cfg = FareConfig(
            category=card.key,
            label=card.label,
            examples=card.examples,
            seats_min=card.seats_min,
            seats_max=card.seats_max,
            fuel_min=card.fuel_min,
            fuel_max=card.fuel_max,
            fare_min=card.fare_min,
            fare_max=card.fare_max,
            rent_min=int(card.rent_min),
            rent_max=int(card.rent_max),
        )
        db.add(cfg)
    for k, v in data.items():
        if k != "category" and v is not None:
            setattr(cfg, k, v)
    await db.commit()
    await db.refresh(cfg)
    return _fare_config_out(cfg)


@router.get("/pricing/overrides")
async def admin_list_pricing_overrides(
    _: User = Depends(require_permission("manage_pricing")),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.scalars(
            select(PricingOverride).order_by(PricingOverride.created_at.desc(), PricingOverride.id.desc())
        )
    ).all()
    return [_override_out(o) for o in rows]


@router.post("/pricing/overrides", status_code=status.HTTP_201_CREATED)
async def admin_create_pricing_override(
    body: AdminPricingOverrideIn,
    admin: User = Depends(require_permission("manage_pricing")),
    db: AsyncSession = Depends(get_db),
):
    override = PricingOverride(
        name=body.name.strip(),
        scope=body.scope,
        corridor_origin=body.corridor_origin.strip() if body.corridor_origin else None,
        corridor_dest=body.corridor_dest.strip() if body.corridor_dest else None,
        delta=body.delta,
        starts_at=aware(body.starts_at),
        ends_at=aware(body.ends_at),
        is_active=body.is_active,
        created_by=admin.id,
    )
    db.add(override)
    await db.commit()
    await db.refresh(override)
    return _override_out(override)


@router.delete("/pricing/overrides/{override_id}", status_code=status.HTTP_204_NO_CONTENT)
async def admin_delete_pricing_override(
    override_id: int,
    _: User = Depends(require_permission("manage_pricing")),
    db: AsyncSession = Depends(get_db),
):
    override = await db.get(PricingOverride, override_id)
    if override is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Pricing override not found")
    await db.delete(override)
    await db.commit()


@router.get("/finance")
async def admin_finance_dashboard(
    _: User = Depends(require_permission("manage_finance")),
    db: AsyncSession = Depends(get_db),
):
    wallets = (await db.scalars(select(DriverWallet).order_by(DriverWallet.balance.asc()).limit(200))).all()
    pending_payouts = (
        await db.scalars(
            select(Transaction)
            .where(Transaction.tx_type == "payout_request", Transaction.status == "pending")
            .order_by(Transaction.created_at.asc())
            .limit(200)
        )
    ).all()
    recent_txs = (
        await db.scalars(select(Transaction).order_by(Transaction.created_at.desc(), Transaction.id.desc()).limit(100))
    ).all()

    total_commission = sum(w.total_commission_paid for w in wallets)
    drivers_over_limit = sum(1 for w in wallets if w.balance <= w.credit_limit)
    pending_payout_total = sum(abs(t.amount) for t in pending_payouts)

    return {
        "summary": {
            "total_commission_paid": total_commission,
            "pending_payouts_count": len(pending_payouts),
            "pending_payouts_amount": pending_payout_total,
            "drivers_over_credit_limit": drivers_over_limit,
        },
        "pending_payouts": [transaction_out(t) for t in pending_payouts],
        "driver_wallets": [driver_wallet_summary(w) for w in wallets],
        "recent_transactions": [transaction_out(t) for t in recent_txs],
    }


@router.post("/finance/payouts/{tx_id}/approve")
async def admin_decide_payout(
    tx_id: int,
    body: AdminPayoutDecisionIn,
    admin: User = Depends(require_permission("manage_finance")),
    db: AsyncSession = Depends(get_db),
):
    tx = await db.scalar(with_row_lock(select(Transaction).where(Transaction.id == tx_id), db))
    if tx is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Payout transaction not found")
    if tx.tx_type != "payout_request" or tx.status != "pending":
        raise HTTPException(status.HTTP_409_CONFLICT, "Transaction is not a pending payout request")

    meta = dict(tx.meta or {})
    meta["reviewed_by"] = admin.id
    if body.note:
        meta["admin_note"] = body.note.strip()

    if body.action == "approve":
        tx.status = "completed"
        tx.tx_type = "payout_completed"
        tx.gateway_ref = body.gateway_ref or f"payout_{tx.id}"
    else:
        tx.status = "rejected"
        refund_amt = abs(tx.amount)
        if tx.wallet_type == "driver":
            w = await get_or_create_driver_wallet(db, tx.user_id, lock=True)
            w.balance += refund_amt
            tx.balance_after = w.balance
        elif tx.wallet_type == "rider":
            w = await get_or_create_rider_wallet(db, tx.user_id, lock=True)
            w.balance += refund_amt
            tx.balance_after = w.balance

    tx.meta = meta
    await db.commit()
    await db.refresh(tx)

    payload = transaction_out(tx)
    await manager.send(tx.user_id, "payout.updated", payload)
    return payload


@router.get("/disputes")
async def admin_list_disputes(
    status_filter: str | None = Query(
        default=None,
        alias="status",
        pattern="^(open|investigating|resolved|dismissed)$",
    ),
    _: User = Depends(require_permission("manage_disputes")),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(Dispute).order_by(Dispute.created_at.desc(), Dispute.id.desc()).limit(300)
    if status_filter:
        stmt = stmt.where(Dispute.status == status_filter)
    rows = (await db.scalars(stmt)).all()
    return [dispute_out(d) for d in rows]


@router.post("/disputes/{dispute_id}/resolve")
async def admin_resolve_dispute(
    dispute_id: int,
    body: AdminDisputeResolveIn,
    admin: User = Depends(require_permission("manage_disputes")),
    db: AsyncSession = Depends(get_db),
):
    dispute = await db.get(Dispute, dispute_id)
    if dispute is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Dispute not found")
    dispute.status = body.status
    dispute.resolution_note = body.resolution_note.strip()
    if body.status in ("resolved", "dismissed"):
        dispute.resolved_by = admin.id
        dispute.resolved_at = now()
    await db.commit()
    await db.refresh(dispute)

    payload = dispute_out(dispute)
    await manager.send(dispute.reporter_id, "dispute.updated", payload)
    return payload
