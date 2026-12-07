from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user
from ..models import Booking, DriverVehicle, Notification, Ride, RideRequest, SosAlert, User
from ..services.realtime import manager
from ..services.serialize import aware, first_name, now

router = APIRouter(tags=["safety"])

TRACK_EXPIRY_HOURS = 2


class SosCreateIn(BaseModel):
    booking_id: int | None = None
    ride_id: int | None = None
    lat: float | None = Field(default=None, ge=-90, le=90)
    lng: float | None = Field(default=None, ge=-180, le=180)
    note: str | None = Field(default=None, max_length=500)


def sos_out(alert: SosAlert, reporter: User | None = None) -> dict:
    return {
        "id": alert.id,
        "booking_id": alert.booking_id,
        "ride_id": alert.ride_id,
        "user_id": alert.user_id,
        "reporter_name": reporter.full_name if reporter else None,
        "reporter_phone": reporter.phone if reporter else None,
        "lat": alert.lat,
        "lng": alert.lng,
        "note": alert.note,
        "status": alert.status,
        "acknowledged_by": alert.acknowledged_by,
        "acknowledged_at": aware(alert.acknowledged_at),
        "resolved_by": alert.resolved_by,
        "resolved_at": aware(alert.resolved_at),
        "resolution_note": alert.resolution_note,
        "created_at": aware(alert.created_at),
    }


@router.post("/api/safety/sos", status_code=status.HTTP_201_CREATED)
async def trigger_sos(
    body: SosCreateIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ride_id = body.ride_id
    if body.booking_id is not None:
        booking = await db.get(Booking, body.booking_id)
        if booking is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Booking not found")
        ride = await db.get(Ride, booking.ride_id)
        if user.id not in (booking.passenger_id, ride.driver_id if ride else None):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "You are not a participant on this booking")
        if ride_id is not None and ride_id != booking.ride_id:
            raise HTTPException(status.HTTP_400_BAD_REQUEST, "ride_id does not match booking's ride")
        ride_id = booking.ride_id
    elif ride_id is not None:
        ride = await db.get(Ride, ride_id)
        if ride is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Ride not found")
        if user.id != ride.driver_id:
            has_booking = await db.scalar(
                select(Booking.id).where(Booking.ride_id == ride_id, Booking.passenger_id == user.id)
            )
            if has_booking is None:
                raise HTTPException(status.HTTP_403_FORBIDDEN, "You are not a participant on this ride")

    alert = SosAlert(
        booking_id=body.booking_id,
        ride_id=ride_id,
        user_id=user.id,
        lat=body.lat,
        lng=body.lng,
        note=body.note.strip() if body.note else None,
        status="active",
    )
    db.add(alert)
    await db.flush()

    admins = (
        await db.scalars(
            select(User).where(User.is_admin.is_(True), User.is_active.is_(True))
        )
    ).all()
    ops_admin_ids = [a.id for a in admins if "manage_rides" in (a.permissions or [])]
    for aid in ops_admin_ids:
        db.add(
            Notification(
                user_id=aid,
                kind="sos.alert",
                title="Emergency SOS Alert",
                body=f"SOS triggered by {user.full_name}" + (f": {alert.note}" if alert.note else ""),
                data={"sos_id": alert.id, "booking_id": alert.booking_id, "ride_id": alert.ride_id},
            )
        )

    await db.commit()
    await db.refresh(alert)

    payload = sos_out(alert, user)
    online = set(manager.online_users())
    online_ops_admins = [aid for aid in ops_admin_ids if aid in online]
    if online_ops_admins:
        await manager.send_many(online_ops_admins, "sos.alert", payload)
    return payload


@router.get("/api/track/{share_token}")
async def public_track_booking(
    share_token: str,
    db: AsyncSession = Depends(get_db),
):
    """Public live-tracking endpoint (no auth). Returns 410 Gone if ride completed > 2h ago."""
    booking = await db.scalar(select(Booking).where(Booking.share_token == share_token))
    if booking is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Tracking link not found")

    ride = await db.get(Ride, booking.ride_id)
    if ride is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Ride not found")

    if ride.status == "completed" or booking.status == "completed":
        completed_ref = aware(ride.completed_at) or aware(booking.alight_time)
        if completed_ref is not None and (now() - completed_ref) > timedelta(hours=TRACK_EXPIRY_HOURS):
            raise HTTPException(
                status.HTTP_410_GONE,
                "Tracking link has expired (ride completed more than 2 hours ago)",
            )

    driver = await db.get(User, ride.driver_id)
    vehicle = await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == ride.driver_id))
    req = await db.get(RideRequest, booking.request_id)

    return {
        "booking_id": booking.id,
        "status": booking.status,
        "ride_status": ride.status,
        "driver_first_name": first_name(driver),
        "vehicle": {
            "category": vehicle.category,
            "model": vehicle.model,
            "plate": vehicle.plate,
        }
        if vehicle
        else None,
        "location": {
            "lat": ride.last_lat,
            "lng": ride.last_lng,
            "at": aware(ride.last_ping_at),
        }
        if ride.last_lat is not None
        else None,
        "route_polyline": ride.route_polyline or (req.route_polyline if req else None),
        "eta_minutes": req.eta_minutes if req else None,
        "pickup": {
            "name": req.pickup_name if req else None,
            "lat": booking.pickup_lat,
            "lng": booking.pickup_lng,
        },
        "dropoff": {
            "name": req.drop_name if req else None,
            "lat": booking.drop_lat,
            "lng": booking.drop_lng,
        },
    }
