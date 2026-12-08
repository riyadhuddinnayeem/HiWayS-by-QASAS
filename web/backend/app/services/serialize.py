"""Turn database rows into JSON-ready dicts for the bidding API."""

from __future__ import annotations

import base64
from datetime import datetime, timezone
from pathlib import Path

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..models import Bid, Booking, DriverVehicle, DriverVerification, Ride, RideRequest, User

_EXT_MIME = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".pdf": "application/pdf"}


def _read_doc_data(doc_path: str | None, legacy_data: str | None) -> str | None:
    if doc_path:
        p = Path(get_settings().uploads_dir) / doc_path
        if p.is_file():
            mime = _EXT_MIME.get(p.suffix.lower(), "application/octet-stream")
            return f"data:{mime};base64,{base64.b64encode(p.read_bytes()).decode('ascii')}"
    return legacy_data


def aware(dt: datetime | None) -> datetime | None:
    """SQLite returns naive datetimes; treat them as UTC."""
    if dt is not None and dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def now() -> datetime:
    return datetime.now(timezone.utc)


def first_name(user: User | None) -> str | None:
    return user.full_name.split()[0] if user else None


def vehicle_out(v: DriverVehicle | None) -> dict | None:
    if v is None:
        return None
    return {"category": v.category, "plate": v.plate, "model": v.model, "seats": v.seats}


def verification_out(v: DriverVerification | None, include_docs: bool = True) -> dict | None:
    if v is None:
        return None
    out = {
        "driver_id": v.driver_id,
        "license_number": v.license_number,
        "license_expiry": v.license_expiry,
        "nid_number": v.nid_number,
        "has_license_doc": bool(v.license_doc_path or v.license_doc_data),
        "license_doc_name": v.license_doc_name,
        "license_doc_path": v.license_doc_path,
        "has_vehicle_doc": bool(v.vehicle_doc_path or v.vehicle_doc_data),
        "vehicle_doc_name": v.vehicle_doc_name,
        "vehicle_doc_path": v.vehicle_doc_path,
        "status": v.status,
        "admin_note": v.admin_note,
        "reviewed_by": v.reviewed_by,
        "submitted_at": aware(v.submitted_at),
        "reviewed_at": aware(v.reviewed_at),
    }
    if include_docs:
        out["license_doc_data"] = _read_doc_data(v.license_doc_path, v.license_doc_data)
        out["vehicle_doc_data"] = _read_doc_data(v.vehicle_doc_path, v.vehicle_doc_data)
    return out


async def verified_drivers(db: AsyncSession, user_ids) -> set[int]:
    ids = list(set(user_ids))
    if not ids:
        return set()
    rows = await db.scalars(
        select(DriverVerification.driver_id).where(
            DriverVerification.driver_id.in_(ids),
            DriverVerification.status == "approved",
        )
    )
    return set(rows.all())


def request_out(r: RideRequest, passenger: User | None = None, passenger_rating: dict | None = None, **extra) -> dict:
    expires = aware(r.expires_at)
    status = r.status
    if status == "open" and expires and expires <= now():
        status = "expired"
    return {
        "id": r.id,
        "status": status,
        "category": r.category,
        "seats": r.seats,
        "pickup": {"name": r.pickup_name, "lat": r.pickup_lat, "lng": r.pickup_lng},
        "dropoff": {"name": r.drop_name, "lat": r.drop_lat, "lng": r.drop_lng},
        "distance_km": r.distance_km,
        "eta_minutes": r.eta_minutes,
        "offered_fare": r.offered_fare,
        "suggested_fare": r.suggested_fare,
        "trip_mode": r.trip_mode,
        "luggage": r.luggage,
        "ac_preferred": r.ac_preferred,
        "pool_preference": r.pool_preference,
        "payment_method": r.payment_method,
        "is_quorum_pool": r.is_quorum_pool,
        "seat_bid_amount": r.seat_bid_amount,
        "pickup_time": aware(r.pickup_time),
        "expires_at": expires,
        "created_at": aware(r.created_at),
        "passenger": {"id": r.passenger_id, "first_name": first_name(passenger), "rating": passenger_rating},
        **extra,
    }


def bid_out(
    b: Bid,
    driver: User | None = None,
    vehicle: DriverVehicle | None = None,
    driver_rating: dict | None = None,
    driver_verified: bool = False,
    **extra,
) -> dict:
    return {
        "id": b.id,
        "request_id": b.request_id,
        "amount": b.amount,
        "status": b.status,
        "created_at": aware(b.created_at),
        "decided_at": aware(b.decided_at),
        "driver": {
            "id": b.driver_id,
            "first_name": first_name(driver),
            "vehicle": vehicle_out(vehicle),
            "rating": driver_rating,
            "verified": driver_verified,
        },
        **extra,
    }


def booking_out(
    bk: Booking,
    ride: Ride | None = None,
    driver: User | None = None,
    vehicle: DriverVehicle | None = None,
    passenger: User | None = None,
    driver_rating: dict | None = None,
    passenger_rating: dict | None = None,
    my_rating: int | None = None,
    driver_verified: bool = False,
    co_riders: list[dict] | None = None,
) -> dict:
    out = {
        "id": bk.id,
        "ride_id": bk.ride_id,
        "request_id": bk.request_id,
        "status": bk.status,
        "seats": bk.seats,
        "agreed_fare": bk.agreed_fare,
        "contracted_km": bk.contracted_km,
        "joined_ongoing": bk.joined_ongoing,
        "pickup_time": aware(bk.pickup_time),
        "pickup": {"lat": bk.pickup_lat, "lng": bk.pickup_lng},
        "dropoff": {"lat": bk.drop_lat, "lng": bk.drop_lng},
        "board_time": aware(bk.board_time),
        "alight_time": aware(bk.alight_time),
        "final_fare": bk.final_fare,
        "fare_detail": bk.fare_detail,
        "pickup_pin": bk.pickup_pin,
        "pin_verified_at": aware(bk.pin_verified_at),
        "share_token": bk.share_token,
        "payment_method": bk.payment_method,
        "payment_status": bk.payment_status,
        "platform_commission": bk.platform_commission,
        "driver_net": bk.driver_net,
        "created_at": aware(bk.created_at),
        # stars the viewer already gave on this trip (None = not rated yet)
        "my_rating": my_rating,
    }
    if co_riders is not None:
        out["co_riders"] = co_riders
    if passenger is not None:
        out["passenger"] = {"id": passenger.id, "first_name": first_name(passenger), "rating": passenger_rating}
    if ride is not None:
        out["ride"] = {
            "id": ride.id,
            "status": ride.status,
            "starts_at": aware(ride.starts_at) or aware(ride.created_at),
            "route_polyline": ride.route_polyline,
            "location": {"lat": ride.last_lat, "lng": ride.last_lng, "at": aware(ride.last_ping_at)}
            if ride.last_lat is not None
            else None,
        }
    if driver is not None:
        out["driver"] = {
            "id": driver.id,
            "first_name": first_name(driver),
            "vehicle": vehicle_out(vehicle),
            "rating": driver_rating,
            "verified": driver_verified,
        }
    return out


async def occupied_seats(db: AsyncSession, ride_id: int) -> int:
    rows = await db.scalars(select(Booking.seats).where(Booking.ride_id == ride_id, Booking.status.in_(("confirmed", "onboard"))))
    return sum(rows.all())


async def ride_out(db: AsyncSession, ride: Ride) -> dict:
    bookings = (await db.scalars(select(Booking).where(Booking.ride_id == ride.id).order_by(Booking.id))).all()
    people = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_([b.passenger_id for b in bookings] or [0])))).all()}
    from . import ratings  # imported here: the ratings service imports this module

    stars = await ratings.briefs(db, [b.passenger_id for b in bookings], ratings.PASSENGER)
    mine = await ratings.given_by(db, ride.driver_id, [b.id for b in bookings])  # what the driver gave each passenger
    return {
        "id": ride.id,
        "status": ride.status,
        "category": ride.category,
        "seats_capacity": ride.seats_capacity,
        "seats_taken": sum(b.seats for b in bookings if b.status in ("confirmed", "onboard")),
        "is_locked": ride.is_locked,
        "quorum_min_seats": ride.quorum_min_seats,
        "quorum_met": ride.quorum_met,
        "starts_at": aware(ride.starts_at) or aware(ride.created_at),
        "odometer_km": round(ride.odometer_km, 2),
        "route_polyline": ride.route_polyline,
        "location": {"lat": ride.last_lat, "lng": ride.last_lng, "at": aware(ride.last_ping_at)} if ride.last_lat is not None else None,
        "created_at": aware(ride.created_at),
        "started_at": aware(ride.started_at),
        "completed_at": aware(ride.completed_at),
        "bookings": [booking_out(b, passenger=people.get(b.passenger_id), passenger_rating=stars.get(b.passenger_id), my_rating=mine.get(b.id)) for b in bookings],
    }


async def get_vehicle(db: AsyncSession, driver_id: int) -> DriverVehicle | None:
    return await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == driver_id))


async def require_vehicle(db: AsyncSession, driver_id: int) -> DriverVehicle:
    v = await get_vehicle(db, driver_id)
    if v is None:
        raise HTTPException(409, "Register your vehicle first (PUT /api/drivers/me/vehicle)")
    return v
