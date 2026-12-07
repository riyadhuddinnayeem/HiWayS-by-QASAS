from datetime import datetime
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import get_db, with_row_lock
from ..deps import get_current_user, require_driver, require_rider
from ..models import DriverVehicle, DriverVerification, FareConfig, RentalBooking, User
from ..services.fare import RATE_CARDS
from ..services.realtime import manager
from ..services.serialize import aware, first_name, now, require_vehicle, vehicle_out

router = APIRouter(prefix="/api/rentals", tags=["rentals"])

INCLUDED_HOURS_PER_DAY = 10
INCLUDED_KM_PER_DAY = 200

OVERTIME_RATE_BY_CATEGORY: dict[str, int] = {
    "sedan": 200,
    "mpv": 250,
    "microbus": 250,
    "grand_cabin": 300,
    "suv": 400,
    "coaster": 400,
}

NIGHT_HALT_BY_CATEGORY: dict[str, int] = {
    "sedan": 500,
    "mpv": 500,
    "microbus": 500,
    "grand_cabin": 600,
    "suv": 700,
    "coaster": 700,
}


class RentalCreateIn(BaseModel):
    category: str = Field(min_length=2, max_length=32)
    pickup_name: str | None = Field(default=None, max_length=120)
    pickup_lat: float = Field(ge=-90, le=90)
    pickup_lng: float = Field(ge=-180, le=180)
    dest_name: str | None = Field(default=None, max_length=120)
    dest_lat: float | None = Field(default=None, ge=-90, le=90)
    dest_lng: float | None = Field(default=None, ge=-180, le=180)
    start_date: datetime
    days: int = Field(default=1, ge=1, le=30)
    fuel_included: bool = False
    payment_method: Literal["cash", "online"] = "online"
    notes: str | None = Field(default=None, max_length=1000)


class RentalStatusIn(BaseModel):
    status: Literal["active", "completed", "cancelled"]


def _round5(val: float) -> int:
    return int(round(val / 5.0) * 5)


async def compute_rental_quote(db: AsyncSession, category: str, days: int, fuel_included: bool) -> dict:
    cfg = await db.scalar(select(FareConfig).where(FareConfig.category == category))
    if cfg is not None:
        rent_mid = (cfg.rent_min + cfg.rent_max) / 2.0
        fuel_min, fuel_max = cfg.fuel_min, cfg.fuel_max
    else:
        card = RATE_CARDS.get(category)
        if card is None:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, f"Unknown vehicle category: {category}")
        rent_mid = card.rent_mid
        fuel_min, fuel_max = card.fuel_min, card.fuel_max

    extra_km_rate = max(15, _round5(fuel_max * 1.25))
    overtime_hour_rate = OVERTIME_RATE_BY_CATEGORY.get(category, 300)
    night_halt_allowance = NIGHT_HALT_BY_CATEGORY.get(category, 600)

    fuel_mid = (fuel_min + fuel_max) / 2.0
    daily_base = rent_mid + (INCLUDED_KM_PER_DAY * fuel_mid if fuel_included else 0.0)
    night_halts = max(0, days - 1) * night_halt_allowance
    quoted_fare = _round5(daily_base * days + night_halts)

    return {
        "quoted_fare": quoted_fare,
        "included_hours_per_day": INCLUDED_HOURS_PER_DAY,
        "included_km_per_day": INCLUDED_KM_PER_DAY,
        "extra_km_rate": extra_km_rate,
        "overtime_hour_rate": overtime_hour_rate,
        "night_halt_allowance": night_halt_allowance,
    }


def rental_out(
    r: RentalBooking,
    rider: User | None = None,
    driver: User | None = None,
    vehicle: DriverVehicle | None = None,
) -> dict:
    return {
        "id": r.id,
        "rider_id": r.rider_id,
        "driver_id": r.driver_id,
        "category": r.category,
        "pickup": {"name": r.pickup_name, "lat": r.pickup_lat, "lng": r.pickup_lng},
        "dropoff": (
            {"name": r.dest_name, "lat": r.dest_lat, "lng": r.dest_lng}
            if r.dest_lat is not None and r.dest_lng is not None
            else ({"name": r.dest_name, "lat": None, "lng": None} if r.dest_name else None)
        ),
        "start_date": aware(r.start_date),
        "days": r.days,
        "notes": r.notes,
        "quoted_fare": r.quoted_fare,
        "fuel_included": r.fuel_included,
        "terms": {
            "included_hours_per_day": r.included_hours_per_day,
            "included_km_per_day": r.included_km_per_day,
            "extra_km_rate": r.extra_km_rate,
            "overtime_hour_rate": r.overtime_hour_rate,
            "night_halt_allowance": r.night_halt_allowance,
            "summary": (
                f"{r.included_hours_per_day}h / {r.included_km_per_day}km/day included; "
                f"extra km {r.extra_km_rate} BDT/km; overtime {r.overtime_hour_rate} BDT/hr; "
                f"night halt {r.night_halt_allowance} BDT/night"
            ),
        },
        "payment_method": r.payment_method,
        "payment_status": r.payment_status,
        "status": r.status,
        "escalated_at": aware(r.escalated_at),
        "claimed_at": aware(r.claimed_at),
        "completed_at": aware(r.completed_at),
        "created_at": aware(r.created_at),
        "rider": {"id": rider.id, "first_name": first_name(rider)} if rider else None,
        "driver": {"id": driver.id, "first_name": first_name(driver), "vehicle": vehicle_out(vehicle)}
        if driver
        else None,
    }


async def _ensure_verified_driver(db: AsyncSession, driver_id: int) -> None:
    if not get_settings().require_driver_verification:
        return
    ver = await db.scalar(select(DriverVerification).where(DriverVerification.driver_id == driver_id))
    if ver is None or ver.status != "approved":
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "Driver verification must be approved before viewing or claiming rentals",
        )


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_rental(
    body: RentalCreateIn,
    rider: User = Depends(require_rider),
    db: AsyncSession = Depends(get_db),
):
    quote = await compute_rental_quote(db, body.category, body.days, body.fuel_included)
    rental = RentalBooking(
        rider_id=rider.id,
        category=body.category,
        pickup_name=body.pickup_name,
        pickup_lat=body.pickup_lat,
        pickup_lng=body.pickup_lng,
        dest_name=body.dest_name,
        dest_lat=body.dest_lat,
        dest_lng=body.dest_lng,
        start_date=aware(body.start_date),
        days=body.days,
        notes=body.notes.strip() if body.notes else None,
        quoted_fare=quote["quoted_fare"],
        fuel_included=body.fuel_included,
        included_km_per_day=quote["included_km_per_day"],
        included_hours_per_day=quote["included_hours_per_day"],
        extra_km_rate=quote["extra_km_rate"],
        overtime_hour_rate=quote["overtime_hour_rate"],
        night_halt_allowance=quote["night_halt_allowance"],
        payment_method=body.payment_method,
        payment_status="unpaid",
        status="pending",
    )
    db.add(rental)
    await db.commit()
    await db.refresh(rental)

    payload = rental_out(rental, rider=rider)
    await manager.notify_drivers(rental.category, "rental.new", payload, exclude=rider.id)
    return payload


@router.get("/mine")
async def list_my_rentals(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.scalars(
            select(RentalBooking)
            .where(or_(RentalBooking.rider_id == user.id, RentalBooking.driver_id == user.id))
            .order_by(RentalBooking.created_at.desc(), RentalBooking.id.desc())
        )
    ).all()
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


@router.get("/open")
async def list_open_rentals(
    driver: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    await _ensure_verified_driver(db, driver.id)
    vehicle = await require_vehicle(db, driver.id)
    rows = (
        await db.scalars(
            select(RentalBooking)
            .where(
                RentalBooking.status == "pending",
                RentalBooking.driver_id.is_(None),
                RentalBooking.category == vehicle.category,
                RentalBooking.rider_id != driver.id,
            )
            .order_by(RentalBooking.start_date.asc(), RentalBooking.id.asc())
        )
    ).all()
    rider_ids = {r.rider_id for r in rows}
    riders = (
        {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(rider_ids)))).all()}
        if rider_ids
        else {}
    )
    return [rental_out(r, rider=riders.get(r.rider_id)) for r in rows]


@router.post("/{rental_id}/claim")
async def claim_rental(
    rental_id: int,
    driver: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    """Atomic first-come-first-served rental claim using row locking + conditional update."""
    await _ensure_verified_driver(db, driver.id)
    vehicle = await require_vehicle(db, driver.id)

    rental = await db.scalar(with_row_lock(select(RentalBooking).where(RentalBooking.id == rental_id), db))
    if rental is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Rental booking not found")
    if rental.rider_id == driver.id:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "You cannot claim your own rental booking")
    if rental.category != vehicle.category:
        raise HTTPException(
            status.HTTP_409_CONFLICT,
            f"Vehicle class mismatch: rental requires {rental.category}, your vehicle is {vehicle.category}",
        )
    if rental.status != "pending" or rental.driver_id is not None:
        raise HTTPException(status.HTTP_409_CONFLICT, "Rental is already claimed or no longer open")

    claimed_time = now()
    res = await db.execute(
        update(RentalBooking)
        .where(
            RentalBooking.id == rental_id,
            RentalBooking.status == "pending",
            RentalBooking.driver_id.is_(None),
        )
        .values(driver_id=driver.id, status="confirmed", claimed_at=claimed_time)
    )
    if res.rowcount != 1:
        await db.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, "Rental was just claimed by another driver")

    await db.commit()
    await db.refresh(rental)
    rider = await db.get(User, rental.rider_id)
    payload = rental_out(rental, rider=rider, driver=driver, vehicle=vehicle)
    await manager.send(rental.rider_id, "rental.claimed", payload)
    return payload


@router.post("/{rental_id}/status")
async def update_rental_status(
    rental_id: int,
    body: RentalStatusIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rental = await db.scalar(with_row_lock(select(RentalBooking).where(RentalBooking.id == rental_id), db))
    if rental is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Rental booking not found")

    is_rider = user.id == rental.rider_id
    is_driver = rental.driver_id is not None and user.id == rental.driver_id
    is_ops_admin = user.is_admin and "manage_rides" in (user.permissions or [])
    if not (is_rider or is_driver or is_ops_admin):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Not allowed to update this rental")

    target = body.status
    if target == "active":
        if not (is_driver or is_ops_admin):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Only the assigned driver can start the rental")
        if rental.status not in ("confirmed", "assigned"):
            raise HTTPException(status.HTTP_409_CONFLICT, f"Cannot start rental from status '{rental.status}'")
        rental.status = "active"
    elif target == "completed":
        if not (is_driver or is_ops_admin):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Only the assigned driver can complete the rental")
        if rental.status not in ("active", "confirmed", "assigned"):
            raise HTTPException(status.HTTP_409_CONFLICT, f"Cannot complete rental from status '{rental.status}'")
        rental.status = "completed"
        rental.completed_at = now()
    elif target == "cancelled":
        if rental.status in ("completed", "cancelled"):
            raise HTTPException(status.HTTP_409_CONFLICT, f"Cannot cancel rental in status '{rental.status}'")
        if rental.status == "active" and not is_ops_admin:
            raise HTTPException(status.HTTP_409_CONFLICT, "Active rental can only be cancelled by operations admin")
        rental.status = "cancelled"

    await db.commit()
    await db.refresh(rental)

    rider = await db.get(User, rental.rider_id)
    driver = await db.get(User, rental.driver_id) if rental.driver_id else None
    vehicle = (
        await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == rental.driver_id))
        if rental.driver_id
        else None
    )
    payload = rental_out(rental, rider=rider, driver=driver, vehicle=vehicle)
    targets = [uid for uid in (rental.rider_id, rental.driver_id) if uid is not None]
    await manager.send_many(targets, "rental.status", payload)
    return payload
