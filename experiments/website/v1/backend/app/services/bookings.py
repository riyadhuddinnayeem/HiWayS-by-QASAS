"""Turning an agreed bid into a booking on a (new or ongoing) ride, with Dual Pool, Quorum, PIN, and Cooldown."""

from __future__ import annotations

import math
import secrets

from fastapi import HTTPException
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import with_row_lock
from ..models import Bid, Booking, DriverVehicle, Ride, RideRequest, User
from . import routing, scheduling
from .fare import estimate_fare
from .realtime import manager
from .serialize import aware, booking_out, first_name, now, occupied_seats, verified_drivers

ACTIVE_RIDE = ("open", "in_progress")
MIN_OFFER_FACTOR = 0.5  # legacy fallback band; BD-DPM guardrails also exposed on estimates
MAX_OFFER_FACTOR = 3.0
QUORUM_CATEGORIES = {"microbus", "grand_cabin", "coaster"}
QUORUM_SEAT_FRACTION = 0.60


def check_cooldown(user: User) -> None:
    """Block booking/bidding if the user is in a 24-hour late-cancellation cooldown."""
    until = aware(user.cooldown_until)
    if until is not None and until > now():
        remaining_min = max(1, int((until - now()).total_seconds() // 60))
        raise HTTPException(
            403,
            f"Your account is in a 24-hour cancellation cooldown ({remaining_min} min remaining).",
        )


def check_price_band(request_category: str, distance_km: float, amount: int) -> dict:
    est = estimate_fare(request_category, distance_km)
    low, high = int(est["total"] * MIN_OFFER_FACTOR), int(est["total"] * MAX_OFFER_FACTOR)
    if not (low <= amount <= high):
        raise HTTPException(
            422,
            f"Price must be between {low} and {high} BDT for this trip (fair fare is about {est['total']} BDT)",
        )
    return est


async def active_rides(db: AsyncSession, driver_id: int) -> list[Ride]:
    """The driver's waiting and running rides: the running one first, then by planned start."""
    rides = (await db.scalars(select(Ride).where(Ride.driver_id == driver_id, Ride.status.in_(ACTIVE_RIDE)))).all()
    return sorted(rides, key=lambda r: (r.status != "in_progress", ride_start(r)))


def ride_start(ride: Ride):
    return aware(ride.starts_at) or aware(ride.created_at)


async def driver_active_ride(db: AsyncSession, driver_id: int) -> Ride | None:
    """The ride the driver is on: the one in progress, otherwise the next one waiting."""
    rides = await active_rides(db, driver_id)
    return rides[0] if rides else None


async def ride_with_room(db: AsyncSession, driver_id: int, vehicle: DriverVehicle, request: RideRequest) -> Ride | None:
    """The driver's ride this request can join (right time, right vehicle, unlocked, free seats),
    or None when a new ride will be created. Raises 409 when the driver cannot take the request at all."""
    if request.category != vehicle.category:
        raise HTTPException(409, "Your vehicle category does not match this request")
    if request.seats > vehicle.seats:
        raise HTTPException(409, "Your vehicle has fewer seats than this request needs")

    # Full-car private bookings always require a fresh exclusive ride (never join an existing shared ride)
    if request.trip_mode == "private_full":
        t, pickup = now(), aware(request.pickup_time)
        fitting = [r for r in await active_rides(db, driver_id) if scheduling.ride_fits(r.status, ride_start(r), pickup, t)]
        if fitting:
            raise HTTPException(409, "A private full-car request cannot join an existing ride at that time")
        return None

    t, pickup = now(), aware(request.pickup_time)
    fitting = [r for r in await active_rides(db, driver_id) if scheduling.ride_fits(r.status, ride_start(r), pickup, t)]
    if not fitting:
        return None
    wanted = pickup or t
    seats_problem = False
    locked_problem = False
    for r in sorted(fitting, key=lambda r: (r.status != "in_progress", abs(ride_start(r) - wanted))):
        if r.is_locked:
            locked_problem = True
            continue
        if r.category != request.category:
            continue
        if await occupied_seats(db, r.id) + request.seats > r.seats_capacity:
            seats_problem = True
            continue
        return r
    if locked_problem and not seats_problem:
        raise HTTPException(409, "Your ride at that time is locked for a private full-car booking")
    if seats_problem:
        raise HTTPException(409, "Your ride at that time does not have enough free seats for this request")
    raise HTTPException(409, "Your ride at that time uses a different vehicle category")


async def co_riders_preview(db: AsyncSession, ride_id: int, exclude_user_id: int | None = None) -> list[dict]:
    """Return privacy-safe co-rider previews (first name, gender, rating — no phone or full name)."""
    from . import ratings

    bookings = (
        await db.scalars(
            select(Booking).where(Booking.ride_id == ride_id, Booking.status.in_(("confirmed", "onboard")))
        )
    ).all()
    pids = [b.passenger_id for b in bookings if b.passenger_id != exclude_user_id]
    if not pids:
        return []
    users = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(pids)))).all()}
    stars = await ratings.briefs(db, pids, ratings.PASSENGER)
    return [
        {
            "first_name": first_name(users.get(pid)),
            "gender": users[pid].gender if pid in users else None,
            "rating": stars.get(pid),
        }
        for pid in pids
        if pid in users
    ]


async def confirm_booking(
    db: AsyncSession,
    request: RideRequest,
    driver_id: int,
    vehicle: DriverVehicle,
    amount: int,
    bid: Bid,
) -> tuple[Booking, Ride, list[int]]:
    """Atomically match a request with row-level locking on PostgreSQL.
    Returns (booking, ride, driver ids whose pending bids were rejected)."""
    ride = await ride_with_room(db, driver_id, vehicle, request)
    if ride is not None:
        # Lock the ride row on PostgreSQL to prevent concurrent seat capacity races
        locked_ride = await db.scalar(with_row_lock(select(Ride).where(Ride.id == ride.id), db))
        if locked_ride is not None:
            ride = locked_ride
            if ride.is_locked:
                raise HTTPException(409, "This ride is locked for a private full-car booking")
            if await occupied_seats(db, ride.id) + request.seats > ride.seats_capacity:
                raise HTTPException(409, "This ride no longer has enough free seats")

    # Compare-and-set: only one concurrent confirmation can move the request from open to matched.
    won = await db.execute(
        update(RideRequest)
        .where(RideRequest.id == request.id, RideRequest.status == "open", RideRequest.expires_at > now())
        .values(status="matched", matched_at=now())
        .execution_options(synchronize_session=False)
    )
    if won.rowcount != 1:
        raise HTTPException(409, "This request was already matched, cancelled or has expired")
    await db.refresh(request)

    joined = ride is not None
    req_poly = request.route_polyline or [[request.pickup_lat, request.pickup_lng], [request.drop_lat, request.drop_lng]]

    if ride is None:
        is_quorum = bool(request.is_quorum_pool and vehicle.category in QUORUM_CATEGORIES)
        quorum_min = math.ceil(vehicle.seats * QUORUM_SEAT_FRACTION) if is_quorum else None
        quorum_met = (request.seats >= quorum_min) if quorum_min is not None else True
        ride = Ride(
            driver_id=driver_id,
            category=vehicle.category,
            seats_capacity=vehicle.seats,
            status="open",
            is_locked=(request.trip_mode == "private_full"),
            route_polyline=req_poly,
            quorum_min_seats=quorum_min,
            quorum_met=quorum_met,
            starts_at=aware(request.pickup_time) or now(),
        )
        db.add(ride)
        await db.flush()
    else:
        if not ride.route_polyline:
            ride.route_polyline = req_poly
        if ride.quorum_min_seats is not None:
            new_taken = (await occupied_seats(db, ride.id)) + request.seats
            ride.quorum_met = new_taken >= ride.quorum_min_seats

    proj_start, proj_end = routing.project_booking_on_route(
        ride.route_polyline,
        request.pickup_lat,
        request.pickup_lng,
        request.drop_lat,
        request.drop_lng,
        request.distance_km,
    )

    booking = Booking(
        ride_id=ride.id,
        request_id=request.id,
        passenger_id=request.passenger_id,
        bid_id=bid.id,
        seats=request.seats,
        agreed_fare=amount,
        contracted_km=request.distance_km,
        pickup_lat=request.pickup_lat,
        pickup_lng=request.pickup_lng,
        drop_lat=request.drop_lat,
        drop_lng=request.drop_lng,
        joined_ongoing=joined,
        pickup_time=request.pickup_time,
        pickup_pin=f"{secrets.randbelow(9000) + 1000}",
        share_token=secrets.token_urlsafe(24),
        payment_method=request.payment_method or "cash",
        payment_status="unpaid",
        proj_start_km=proj_start,
        proj_end_km=proj_end,
    )
    db.add(booking)

    bid.status = "accepted"
    bid.amount = amount
    bid.decided_at = now()

    losers = (await db.scalars(select(Bid).where(Bid.request_id == request.id, Bid.id != bid.id, Bid.status == "pending"))).all()
    for other in losers:
        other.status = "rejected"
        other.decided_at = now()
    await db.flush()
    return booking, ride, [b.driver_id for b in losers]


async def announce_booking(
    db: AsyncSession,
    request: RideRequest,
    booking: Booking,
    ride: Ride,
    driver: User,
    vehicle: DriverVehicle,
    rejected_drivers: list[int],
) -> None:
    """Push the confirmation to both sides and tell the drivers who lost the request. Call after commit."""
    from . import ratings

    passenger = await db.get(User, request.passenger_id)
    driver_stars = (await ratings.briefs(db, [driver.id], ratings.DRIVER))[driver.id]
    passenger_stars = (await ratings.briefs(db, [passenger.id], ratings.PASSENGER))[passenger.id]
    is_verified = driver.id in await verified_drivers(db, [driver.id])
    co_riders = await co_riders_preview(db, ride.id, exclude_user_id=request.passenger_id)
    await manager.send(
        request.passenger_id,
        "booking.confirmed",
        booking_out(
            booking,
            ride=ride,
            driver=driver,
            vehicle=vehicle,
            driver_rating=driver_stars,
            driver_verified=is_verified,
            co_riders=co_riders,
        ),
    )
    await manager.send(
        driver.id,
        "booking.confirmed",
        booking_out(booking, ride=ride, passenger=passenger, passenger_rating=passenger_stars),
    )
    await manager.send_many(rejected_drivers, "bid.rejected", {"request_id": request.id, "reason": "request matched with another driver"})
