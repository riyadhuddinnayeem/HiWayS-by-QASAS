from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import get_db
from ..deps import get_current_user, require_driver
from ..models import Booking, Dispute, DriverVehicle, Ride, RideRequest, Transaction, User
from ..schemas import DropoffIn, LocationIn, PickupPinIn, RideRouteUpdateIn
from ..services import geo, ratings, scheduling
from ..services.bookings import active_rides, co_riders_preview, driver_active_ride, ride_start
from ..services.payments import get_or_create_rider_wallet
from ..services.realtime import manager
from ..services.serialize import aware, booking_out, get_vehicle, now, ride_out, verified_drivers
from ..services.settlement import BookingSpan, settle_booking_win_win

router = APIRouter(prefix="/api", tags=["rides"])

MAX_JUMP_KM = 100.0  # a single GPS ping further away than this moves the marker but is not added to the odometer
GRACE_CANCEL_MINUTES = 5
SCHEDULED_FREE_CANCEL_HOURS = 2
COOLDOWN_STRIKES = 3
COOLDOWN_HOURS = 24
COLLUSION_PROXIMITY_KM = 0.5


async def _my_ride(db: AsyncSession, ride_id: int, user: User) -> Ride:
    ride = await db.get(Ride, ride_id)
    if ride is None or ride.driver_id != user.id:
        raise HTTPException(404, "Ride not found")
    return ride


async def _my_booking(db: AsyncSession, ride: Ride, booking_id: int) -> Booking:
    bk = await db.get(Booking, booking_id)
    if bk is None or bk.ride_id != ride.id:
        raise HTTPException(404, "Booking not found")
    return bk


async def _passengers_of(db: AsyncSession, ride_id: int, statuses=("confirmed", "onboard")) -> list[int]:
    return list((await db.scalars(select(Booking.passenger_id).where(Booking.ride_id == ride_id, Booking.status.in_(statuses)))).all())


# ------------------------------------------------------------------ driver


async def _begin(db: AsyncSession, ride: Ride) -> None:
    """Move a waiting ride to in progress, if the driver is free and it is not too early."""
    other = await db.scalar(select(Ride.id).where(Ride.driver_id == ride.driver_id, Ride.status == "in_progress", Ride.id != ride.id))
    if other:
        raise HTTPException(409, "You already have a ride in progress. Finish it before starting another")
    due = ride_start(ride)
    if not scheduling.can_start(due, now()):
        raise HTTPException(409, f"This ride is scheduled for {scheduling.when_text(due)}. You can start it up to 3 hours before")
    ride.status, ride.started_at = "in_progress", now()


async def _commit_begin(db: AsyncSession) -> None:
    try:
        await db.commit()
    except IntegrityError:  # two rides started at the same moment: the database allows only one
        await db.rollback()
        raise HTTPException(409, "You already have a ride in progress. Finish it before starting another") from None


@router.get("/rides")
async def my_rides(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    """All the driver's waiting and running rides: the running one first, then by planned start."""
    return [await ride_out(db, r) for r in await active_rides(db, user.id)]


@router.get("/rides/active")
async def active_ride(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    """The ride the driver is on: the one in progress, otherwise the next one waiting."""
    ride = await driver_active_ride(db, user.id)
    return await ride_out(db, ride) if ride else None


@router.get("/rides/{ride_id}")
async def get_ride(ride_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    ride = await db.get(Ride, ride_id)
    if ride is None:
        raise HTTPException(404, "Ride not found")
    if ride.driver_id == user.id:
        return await ride_out(db, ride)
    mine = await db.scalar(select(Booking).where(Booking.ride_id == ride.id, Booking.passenger_id == user.id))
    if mine is None:
        raise HTTPException(404, "Ride not found")
    driver = await db.get(User, ride.driver_id)
    stars = (await ratings.briefs(db, [driver.id], ratings.DRIVER))[driver.id]
    given = await ratings.given_by(db, user.id, [mine.id])
    is_verified = driver.id in await verified_drivers(db, [driver.id])
    return booking_out(
        mine,
        ride=ride,
        driver=driver,
        vehicle=await get_vehicle(db, ride.driver_id),
        driver_rating=stars,
        my_rating=given.get(mine.id),
        driver_verified=is_verified,
    )


@router.post("/rides/{ride_id}/start")
async def start_ride(ride_id: int, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    ride = await _my_ride(db, ride_id, user)
    if ride.status != "open":
        raise HTTPException(409, f"This ride is already {ride.status}")
    await _begin(db, ride)
    await _commit_begin(db)
    await manager.send_many(await _passengers_of(db, ride.id), "ride.started", {"ride_id": ride.id})
    return await ride_out(db, ride)


@router.post("/rides/{ride_id}/location")
async def update_location(ride_id: int, body: LocationIn, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    """GPS ping from the driver's app. While the ride is in progress the odometer grows with each ping;
    it is what the fare split is measured on."""
    ride = await _my_ride(db, ride_id, user)
    if ride.status not in ("open", "in_progress"):
        raise HTTPException(409, f"This ride is already {ride.status}")
    if ride.status == "in_progress" and ride.last_lat is not None:
        step = geo.haversine_km(ride.last_lat, ride.last_lng, body.lat, body.lng)
        if step <= MAX_JUMP_KM:
            ride.odometer_km += step
    ride.last_lat, ride.last_lng, ride.last_ping_at = body.lat, body.lng, now()
    await db.commit()
    recipients = list({*(await _passengers_of(db, ride.id)), user.id})
    await manager.send_many(
        recipients,
        "ride.location",
        {"ride_id": ride.id, "lat": body.lat, "lng": body.lng, "odometer_km": round(ride.odometer_km, 2)},
    )
    return {"odometer_km": round(ride.odometer_km, 2)}


@router.put("/rides/{ride_id}/route")
async def update_ride_route(
    ride_id: int,
    body: RideRouteUpdateIn,
    user: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    """Driver switches the active road route (e.g., to an OSRM alternative) and broadcasts it to passengers."""
    ride = await _my_ride(db, ride_id, user)
    if ride.status not in ("open", "in_progress"):
        raise HTTPException(409, f"This ride is already {ride.status}")

    cleaned: list[list[float]] = []
    for idx, pt in enumerate(body.polyline):
        if len(pt) != 2:
            raise HTTPException(422, f"Route point {idx} must be [lat, lng]")
        lat, lng = float(pt[0]), float(pt[1])
        try:
            geo.assert_in_bangladesh(lat, lng, f"Route point {idx}")
        except ValueError as e:
            raise HTTPException(422, str(e)) from e
        cleaned.append([lat, lng])

    ride.route_polyline = cleaned
    await db.commit()
    await manager.send_many(
        await _passengers_of(db, ride.id),
        "ride.route_updated",
        {
            "ride_id": ride.id,
            "route_polyline": cleaned,
            "distance_km": body.distance_km,
            "duration_min": body.duration_min,
            "summary": body.summary,
            "route_index": body.route_index,
        },
    )
    return await ride_out(db, ride)


@router.post("/rides/{ride_id}/bookings/{booking_id}/pickup")
async def pickup(
    ride_id: int,
    booking_id: int,
    body: PickupPinIn | None = None,
    user: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    ride = await _my_ride(db, ride_id, user)
    bk = await _my_booking(db, ride, booking_id)
    if bk.status != "confirmed":
        raise HTTPException(409, f"This booking is {bk.status}")
    if ride.quorum_min_seats is not None and not ride.quorum_met:
        raise HTTPException(409, "Minimum seat quorum has not been met yet for this pooled ride")

    # Verify 4-digit Pickup PIN when required or supplied
    raw_pin = (body.pin or body.pickup_pin) if body else None
    pin_supplied = raw_pin.strip() if raw_pin is not None else None
    if get_settings().require_pickup_pin or pin_supplied is not None:
        if not pin_supplied:
            raise HTTPException(422, "Pickup PIN is required to board this passenger")
        if bk.pickup_pin and pin_supplied != bk.pickup_pin:
            raise HTTPException(400, "Incorrect pickup PIN")
        bk.pin_verified_at = now()

    if ride.status == "open":  # the first pickup starts the ride
        await _begin(db, ride)
    elif ride.status != "in_progress":
        raise HTTPException(409, f"This ride is already {ride.status}")
    bk.status, bk.board_km, bk.board_time = "onboard", ride.odometer_km, now()
    await _commit_begin(db)
    await manager.send(bk.passenger_id, "booking.pickedup", {"booking_id": bk.id, "ride_id": ride.id})
    return booking_out(bk)


@router.post("/rides/{ride_id}/bookings/{booking_id}/dropoff")
async def dropoff(ride_id: int, booking_id: int, body: DropoffIn | None = None, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    """Passenger gets off. Their fare liability ends now and the final fare is calculated via HiWayS Win-Win Split."""
    ride = await _my_ride(db, ride_id, user)
    bk = await _my_booking(db, ride, booking_id)
    if bk.status != "onboard":
        raise HTTPException(409, f"This booking is {bk.status}, only a passenger on board can be dropped off")

    lat = body.lat if body and body.lat is not None else ride.last_lat
    lng = body.lng if body and body.lng is not None else ride.last_lng
    if lat is not None and lng is not None:
        ride.last_lat, ride.last_lng, ride.last_ping_at = lat, lng, now()

    everyone = (await db.scalars(select(Booking).where(Booking.ride_id == ride.id, Booking.status.in_(("onboard", "completed"))))).all()
    alight_km = ride.odometer_km

    spans: list[BookingSpan] = []
    for b in everyone:
        if b.proj_start_km is not None and b.proj_end_km is not None and b.proj_end_km > b.proj_start_km:
            p_start, p_end = b.proj_start_km, b.proj_end_km
        else:
            p_start = b.board_km if b.board_km is not None else 0.0
            p_end = (b.alight_km if (b.id != bk.id and b.alight_km is not None) else max(alight_km, p_start + b.contracted_km))
        spans.append(
            BookingSpan(
                booking_id=b.id,
                seats=b.seats,
                agreed_fare=b.agreed_fare,
                contracted_km=b.contracted_km,
                proj_start_km=p_start,
                proj_end_km=p_end,
            )
        )
    me_span = next(s for s in spans if s.booking_id == bk.id)

    minutes = (now() - aware(bk.board_time)).total_seconds() / 60
    exit_gap = geo.haversine_km(lat, lng, bk.drop_lat, bk.drop_lng) if lat is not None and lng is not None else None
    detail = settle_booking_win_win(
        me_span,
        spans,
        category=ride.category,
        ridden_km=max(0.0, alight_km - (bk.board_km or 0.0)),
        minutes_aboard=minutes,
        distance_from_destination_km=exit_gap,
    )
    bk.status, bk.alight_km, bk.alight_time = "completed", alight_km, now()
    bk.platform_commission = detail["platform_commission"]
    bk.driver_net = detail["driver_net"]

    # Credit Rider Wallet if an online-paid shared booking settled below agreed_fare
    wallet_refund = 0
    if bk.payment_method != "cash" and bk.payment_status == "paid" and detail["final_fare"] < bk.agreed_fare:
        refund_amt = bk.agreed_fare - detail["final_fare"]
        idem_key = f"wws_refund_bk_{bk.id}"
        existing_refund = await db.scalar(select(Transaction).where(Transaction.idempotency_key == idem_key))
        if existing_refund is None:
            r_wallet = await get_or_create_rider_wallet(db, bk.passenger_id, lock=True)
            r_wallet.balance += refund_amt
            db.add(
                Transaction(
                    idempotency_key=idem_key,
                    user_id=bk.passenger_id,
                    booking_id=bk.id,
                    wallet_type="rider",
                    tx_type="shared_ride_refund",
                    amount=refund_amt,
                    balance_after=r_wallet.balance,
                    gateway=bk.payment_method,
                    status="completed",
                    meta={"agreed_fare": bk.agreed_fare, "final_fare": detail["final_fare"]},
                )
            )
        wallet_refund = refund_amt
    detail["wallet_refund"] = wallet_refund
    bk.final_fare, bk.fare_detail = detail["final_fare"], detail

    passenger = await db.get(User, bk.passenger_id)
    if passenger is not None and passenger.consecutive_late_cancels > 0:
        passenger.consecutive_late_cancels = 0
    await db.commit()
    out = booking_out(bk)
    await manager.send(bk.passenger_id, "booking.completed", out)
    return out


@router.post("/rides/{ride_id}/bookings/{booking_id}/cancel")
async def driver_cancel_booking(ride_id: int, booking_id: int, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    """The driver cancels a booking that has not been picked up (for example a no-show)."""
    ride = await _my_ride(db, ride_id, user)
    bk = await _my_booking(db, ride, booking_id)
    return await _cancel_booking(db, bk, "driver")


@router.post("/rides/{ride_id}/complete")
async def complete_ride(ride_id: int, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    ride = await _my_ride(db, ride_id, user)
    if ride.status not in ("open", "in_progress"):
        raise HTTPException(409, f"This ride is already {ride.status}")
    bookings = (await db.scalars(select(Booking).where(Booking.ride_id == ride.id))).all()
    if any(b.status == "onboard" for b in bookings):
        raise HTTPException(409, "Drop off every passenger on board before completing the ride")
    waiting = [b for b in bookings if b.status == "confirmed"]
    for b in waiting:
        b.status = "cancelled"
        req = await db.get(RideRequest, b.request_id)
        req.status = "cancelled"
    ride.status, ride.completed_at = "completed", now()
    await db.commit()
    await manager.send_many([b.passenger_id for b in waiting], "booking.cancelled", {"ride_id": ride.id, "reason": "the driver finished the ride before pickup"})
    return await ride_out(db, ride)


# ------------------------------------------------------------------ passenger


async def _cancel_booking(db: AsyncSession, bk: Booking, by: str) -> dict:
    if bk.status != "confirmed":
        raise HTTPException(409, f"This booking is {bk.status}. Only a booking that has not been picked up can be cancelled")
    t_now = now()
    bk.status = "cancelled"
    req = await db.get(RideRequest, bk.request_id)
    req.status = "cancelled"
    ride = await db.get(Ride, bk.ride_id)

    # Grace-window cancellation & 3-strike 24h cooldown check
    created = aware(bk.created_at) or t_now
    pickup_t = aware(bk.pickup_time)
    in_grace = (t_now - created) <= timedelta(minutes=GRACE_CANCEL_MINUTES)
    far_scheduled = pickup_t is not None and (pickup_t - t_now) > timedelta(hours=SCHEDULED_FREE_CANCEL_HOURS)
    late_cancel = not (in_grace or far_scheduled)
    offender_id = bk.passenger_id if by == "passenger" else ride.driver_id
    if late_cancel:
        offender = await db.get(User, offender_id)
        if offender is not None:
            offender.consecutive_late_cancels = (offender.consecutive_late_cancels or 0) + 1
            offender.completion_rate = max(0.0, round((offender.completion_rate if offender.completion_rate is not None else 1.0) - 0.05, 3))
            if offender.consecutive_late_cancels >= COOLDOWN_STRIKES:
                offender.cooldown_until = t_now + timedelta(hours=COOLDOWN_HOURS)

    # Collusion telemetry flag: cancellation after driver GPS was within 500 m of pickup
    if ride.last_lat is not None and ride.last_lng is not None:
        dist_to_pickup = geo.haversine_km(ride.last_lat, ride.last_lng, bk.pickup_lat, bk.pickup_lng)
        if dist_to_pickup <= COLLUSION_PROXIMITY_KM:
            db.add(
                Dispute(
                    booking_id=bk.id,
                    reporter_id=offender_id,
                    against_user_id=(ride.driver_id if by == "passenger" else bk.passenger_id),
                    category="collusion_flag",
                    description=f"Auto-flagged: booking cancelled by {by} while driver was {round(dist_to_pickup * 1000)}m from pickup.",
                )
            )

    await db.commit()
    other = ride.driver_id if by == "passenger" else bk.passenger_id
    await manager.send(other, "booking.cancelled", {"booking_id": bk.id, "ride_id": bk.ride_id, "cancelled_by": by, "late_cancel": late_cancel})
    out = booking_out(bk)
    out["late_cancel"] = late_cancel
    return out


@router.get("/bookings/mine")
async def my_bookings(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    bookings = (await db.scalars(select(Booking).where(Booking.passenger_id == user.id).order_by(Booking.id.desc()).limit(100))).all()
    rides = {r.id: r for r in (await db.scalars(select(Ride).where(Ride.id.in_([b.ride_id for b in bookings] or [0])))).all()}
    drivers = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_([r.driver_id for r in rides.values()] or [0])))).all()}
    vehicles = {v.driver_id: v for v in (await db.scalars(select(DriverVehicle).where(DriverVehicle.driver_id.in_(list(drivers) or [0])))).all()}
    stars = await ratings.briefs(db, list(drivers), ratings.DRIVER)
    verified = await verified_drivers(db, list(drivers))
    given = await ratings.given_by(db, user.id, [b.id for b in bookings])
    return [
        booking_out(
            b,
            ride=rides[b.ride_id],
            driver=drivers.get(rides[b.ride_id].driver_id),
            vehicle=vehicles.get(rides[b.ride_id].driver_id),
            driver_rating=stars.get(rides[b.ride_id].driver_id),
            my_rating=given.get(b.id),
            driver_verified=rides[b.ride_id].driver_id in verified,
        )
        for b in bookings
    ]


@router.get("/bookings/{booking_id}")
async def get_booking(booking_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    bk = await db.get(Booking, booking_id)
    if bk is None or bk.passenger_id != user.id:
        raise HTTPException(404, "Booking not found")
    ride = await db.get(Ride, bk.ride_id)
    stars = (await ratings.briefs(db, [ride.driver_id], ratings.DRIVER))[ride.driver_id]
    given = await ratings.given_by(db, user.id, [bk.id])
    is_verified = ride.driver_id in await verified_drivers(db, [ride.driver_id])
    return booking_out(
        bk,
        ride=ride,
        driver=await db.get(User, ride.driver_id),
        vehicle=await get_vehicle(db, ride.driver_id),
        driver_rating=stars,
        my_rating=given.get(bk.id),
        driver_verified=is_verified,
        co_riders=await co_riders_preview(db, ride.id, exclude_user_id=user.id),
    )


@router.post("/bookings/{booking_id}/cancel")
async def cancel_booking(booking_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    bk = await db.get(Booking, booking_id)
    if bk is None or bk.passenger_id != user.id:
        raise HTTPException(404, "Booking not found")
    return await _cancel_booking(db, bk, "passenger")
