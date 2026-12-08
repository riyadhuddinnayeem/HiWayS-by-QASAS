from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user, require_driver, require_rider, require_verified_driver
from ..models import Bid, Corridor, DriverVehicle, RideRequest, User
from ..schemas import CounterIn, RideRequestIn
from ..services import fare, geo, ratings, routing, scheduling
from ..services.bookings import announce_booking, check_cooldown, check_price_band, confirm_booking, ride_with_room
from ..services.realtime import manager
from ..services.serialize import aware, bid_out, booking_out, now, request_out, require_vehicle, verified_drivers

router = APIRouter(prefix="/api", tags=["requests"])

MAX_OPEN_REQUESTS = 5
MAX_PENDING_BIDS_PER_DRIVER = 3


async def _get_request(db: AsyncSession, request_id: int) -> RideRequest:
    r = await db.get(RideRequest, request_id)
    if r is None:
        raise HTTPException(404, "Request not found")
    return r


def _is_open(r: RideRequest) -> bool:
    return r.status == "open" and aware(r.expires_at) > now()


async def _bid_counts(db: AsyncSession, ids: list[int]) -> dict[int, int]:
    if not ids:
        return {}
    rows = await db.execute(select(Bid.request_id, func.count()).where(Bid.request_id.in_(ids), Bid.status == "pending").group_by(Bid.request_id))
    return {rid: n for rid, n in rows.all()}


# ------------------------------------------------------------------ passenger side


@router.post("/requests", status_code=status.HTTP_201_CREATED)
async def create_request(body: RideRequestIn, user: User = Depends(require_rider), db: AsyncSession = Depends(get_db)):
    """Put a trip into the Passenger Pool with an offered fare."""
    check_cooldown(user)
    if body.category not in fare.RATE_CARDS:
        raise HTTPException(422, f"Unknown vehicle category: {body.category}")
    card = fare.RATE_CARDS[body.category]
    if body.seats > card.seats_max:
        raise HTTPException(422, f"A {card.label} carries at most {card.seats_max} passengers")
    if body.pool_preference == "women_only" and user.gender == "male":
        raise HTTPException(422, "Women-only co-rider pool is restricted to female passengers")

    if not (geo.roughly_in_bangladesh(body.pickup.lat, body.pickup.lng) and geo.roughly_in_bangladesh(body.dropoff.lat, body.dropoff.lng)):
        raise HTTPException(422, "Pickup and drop-off must both be in Bangladesh")
    straight = geo.haversine_km(body.pickup.lat, body.pickup.lng, body.dropoff.lat, body.dropoff.lng)
    if straight < 1.0:
        raise HTTPException(422, "Pickup and drop-off are too close together for an intercity trip")

    route = await routing.route_trip(body.pickup.lat, body.pickup.lng, body.dropoff.lat, body.dropoff.lng)
    if body.distance_km is not None:
        if not (straight * 0.95 <= body.distance_km <= straight * 3):
            raise HTTPException(422, "The given distance does not fit the pickup and drop-off points")
        distance = body.distance_km
    else:
        distance = route.distance_km

    est = check_price_band(body.category, distance, body.offered_fare)
    est["toll_advisory"] = route.toll_advisory
    est["route_source"] = route.source
    est["toll_advisory"] = route.toll_advisory
    est["route_source"] = route.source
    if body.pickup_time is not None:
        try:
            scheduling.check_pickup_time(body.pickup_time, now())
        except ValueError as exc:
            raise HTTPException(422, str(exc)) from None

    open_now = await db.scalar(
        select(func.count()).select_from(RideRequest).where(
            RideRequest.passenger_id == user.id, RideRequest.status == "open", RideRequest.expires_at > now()
        )
    )
    if open_now >= MAX_OPEN_REQUESTS:
        raise HTTPException(409, f"You already have {MAX_OPEN_REQUESTS} open requests. Cancel one first")

    exp_minutes = body.expires_in_minutes if body.expires_in_minutes is not None else 30
    r = RideRequest(
        passenger_id=user.id,
        category=body.category,
        seats=body.seats,
        pickup_name=body.pickup.name, pickup_lat=body.pickup.lat, pickup_lng=body.pickup.lng,
        drop_name=body.dropoff.name, drop_lat=body.dropoff.lat, drop_lng=body.dropoff.lng,
        distance_km=distance,
        eta_minutes=route.duration_min,
        route_polyline=route.polyline,
        offered_fare=body.offered_fare,
        suggested_fare=est["total"],
        pickup_time=body.pickup_time,
        trip_mode=body.trip_mode,
        luggage=body.luggage,
        ac_preferred=body.ac_preferred,
        pool_preference=body.pool_preference,
        payment_method=body.payment_method,
        is_quorum_pool=body.is_quorum_pool,
        seat_bid_amount=body.seat_bid_amount,
        expires_at=scheduling.request_expiry(body.pickup_time, exp_minutes, now()),
    )
    db.add(r)
    await db.commit()
    await db.refresh(r)
    stars = (await ratings.briefs(db, [user.id], ratings.PASSENGER))[user.id]
    out = request_out(r, user, stars, estimate=est, bids_count=0)
    await manager.notify_drivers(r.category, "request.new", request_out(r, user, stars), exclude=user.id)
    return out


@router.get("/requests/mine")
async def my_requests(
    status_filter: str | None = Query(default=None, alias="status", pattern="^(open|matched|cancelled|expired)$"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(RideRequest).where(RideRequest.passenger_id == user.id).order_by(RideRequest.id.desc()).limit(100)
    rows = (await db.scalars(stmt)).all()
    counts = await _bid_counts(db, [r.id for r in rows])
    out = [request_out(r, user, bids_count=counts.get(r.id, 0)) for r in rows]
    return [r for r in out if not status_filter or r["status"] == status_filter]


@router.get("/requests/{request_id}")
async def get_request(request_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    r = await _get_request(db, request_id)
    passenger = await db.get(User, r.passenger_id)
    if r.passenger_id == user.id:
        bids = (await db.scalars(select(Bid).where(Bid.request_id == r.id).order_by(Bid.id.desc()))).all()
        return request_out(r, passenger, bids=await _bid_list(db, bids))
    if user.is_driver and _is_open(r):
        mine = await db.scalar(select(Bid).where(Bid.request_id == r.id, Bid.driver_id == user.id).order_by(Bid.id.desc()))
        stars = (await ratings.briefs(db, [r.passenger_id], ratings.PASSENGER))[r.passenger_id]
        return request_out(r, passenger, stars, my_bid={"id": mine.id, "amount": mine.amount, "status": mine.status} if mine else None)
    raise HTTPException(404, "Request not found")


async def _bid_list(db: AsyncSession, bids: list[Bid]) -> list[dict]:
    driver_ids = [b.driver_id for b in bids]
    drivers = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(driver_ids or [0])))).all()}
    vehicles = {v.driver_id: v for v in (await db.scalars(select(DriverVehicle).where(DriverVehicle.driver_id.in_(driver_ids or [0])))).all()}
    stars = await ratings.briefs(db, driver_ids, ratings.DRIVER)
    verified = await verified_drivers(db, driver_ids)
    return [bid_out(b, drivers.get(b.driver_id), vehicles.get(b.driver_id), stars[b.driver_id], driver_verified=b.driver_id in verified) for b in bids]


@router.get("/requests/{request_id}/bids")
async def request_bids(request_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    r = await _get_request(db, request_id)
    if r.passenger_id != user.id:
        raise HTTPException(404, "Request not found")
    bids = (await db.scalars(select(Bid).where(Bid.request_id == r.id).order_by(Bid.id.desc()))).all()
    return await _bid_list(db, bids)


@router.post("/requests/{request_id}/cancel")
async def cancel_request(request_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    r = await _get_request(db, request_id)
    if r.passenger_id != user.id:
        raise HTTPException(404, "Request not found")
    if r.status != "open":
        raise HTTPException(409, "Only open requests can be cancelled here. A matched trip is cancelled from its booking")
    r.status = "cancelled"
    pending = (await db.scalars(select(Bid).where(Bid.request_id == r.id, Bid.status == "pending"))).all()
    for b in pending:
        b.status, b.decided_at = "expired", now()
    await db.commit()
    await manager.send_many([b.driver_id for b in pending], "request.cancelled", {"request_id": r.id})
    return {"id": r.id, "status": "cancelled"}


# ------------------------------------------------------------------ driver side


@router.get("/pool")
async def pool(
    corridor_id: int | None = Query(default=None, description="Only requests along this saved corridor"),
    near_lat: float | None = Query(default=None, ge=-90, le=90),
    near_lng: float | None = Query(default=None, ge=-180, le=180),
    radius_km: float = Query(default=30, gt=0, le=500, description="Pickup radius around near_lat/near_lng"),
    sort: str = Query(default="newest", pattern="^(newest|pickup)$", description="newest first, or soonest pickup first"),
    leaving_within_hours: int | None = Query(default=None, ge=1, le=336, description="Only pickups due within this many hours"),
    trip_mode: str | None = Query(default=None, pattern="^(shared|private_full)$"),
    pool_preference: str | None = Query(default=None, pattern="^(any|women_only|family_only)$"),
    user: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    """The Passenger Pool for a driver: open requests of the driver's vehicle category.
    With no filters it is the whole open pool. ``corridor_id`` keeps only requests along that corridor;
    ``near_lat``/``near_lng`` keep only pickups within ``radius_km``."""
    vehicle = await require_vehicle(db, user.id)
    if (near_lat is None) != (near_lng is None):
        raise HTTPException(422, "Give both near_lat and near_lng")

    corridor = None
    if corridor_id is not None:
        corridor = await db.get(Corridor, corridor_id)
        if corridor is None or corridor.driver_id != user.id:
            raise HTTPException(404, "Corridor not found")

    route = (
        [(corridor.origin_lat, corridor.origin_lng), *[tuple(p) for p in (corridor.via or [])], (corridor.dest_lat, corridor.dest_lng)]
        if corridor
        else []
    )
    rows = (
        await db.execute(
            select(RideRequest, User)
            .join(User, User.id == RideRequest.passenger_id)
            .where(
                RideRequest.status == "open",
                RideRequest.expires_at > now(),
                RideRequest.category == vehicle.category,
                RideRequest.passenger_id != user.id,
            )
            .order_by(RideRequest.id.desc())
            .limit(500)
        )
    ).all()

    my_bids = {
        b.request_id: b
        for b in (await db.scalars(select(Bid).where(Bid.driver_id == user.id, Bid.status == "pending", Bid.request_id.in_([r.id for r, _ in rows] or [0])))).all()
    }
    counts = await _bid_counts(db, [r.id for r, _ in rows])
    stars = await ratings.briefs(db, [r.passenger_id for r, _ in rows], ratings.PASSENGER)

    out = []
    for r, passenger in rows:
        extra: dict = {}
        if trip_mode and r.trip_mode != trip_mode:
            continue
        if pool_preference and r.pool_preference != pool_preference:
            continue
        if corridor and not geo.corridor_matches(route, corridor.width_km, (r.pickup_lat, r.pickup_lng), (r.drop_lat, r.drop_lng)):
            continue
        if near_lat is not None:
            d = geo.haversine_km(near_lat, near_lng, r.pickup_lat, r.pickup_lng)
            if d > radius_km:
                continue
            extra["distance_to_pickup_km"] = round(d, 1)
        mine = my_bids.get(r.id)
        out.append(
            request_out(
                r, passenger, stars[r.passenger_id],
                bids_count=counts.get(r.id, 0),
                my_bid={"id": mine.id, "amount": mine.amount, "status": mine.status} if mine else None,
                **extra,
            )
        )
    horizon = now() + timedelta(hours=leaving_within_hours) if leaving_within_hours else None
    if horizon is not None:
        out = [x for x in out if (x["pickup_time"] or now()) <= horizon]
    if sort == "pickup":
        out.sort(key=lambda x: x["pickup_time"] or x["created_at"])  # as-soon-as-possible requests count from when they were posted
    elif near_lat is not None:
        out.sort(key=lambda x: x["distance_to_pickup_km"])
    return out[:200]


async def _driver_checks(db: AsyncSession, user: User, request_id: int) -> tuple[RideRequest, DriverVehicle]:
    r = await _get_request(db, request_id)
    vehicle = await require_vehicle(db, user.id)
    if r.passenger_id == user.id:
        raise HTTPException(400, "You cannot bid on your own request")
    if not _is_open(r):
        raise HTTPException(409, "This request is no longer open")
    if r.category != vehicle.category:
        raise HTTPException(409, "Your vehicle category does not match this request")
    return r, vehicle


@router.post("/requests/{request_id}/accept", status_code=status.HTTP_201_CREATED)
async def accept_offer(request_id: int, user: User = Depends(require_verified_driver), db: AsyncSession = Depends(get_db)):
    """The driver agrees to the passenger's offered fare: the booking is confirmed immediately."""
    check_cooldown(user)
    r, vehicle = await _driver_checks(db, user, request_id)

    for old in (await db.scalars(select(Bid).where(Bid.request_id == r.id, Bid.driver_id == user.id, Bid.status == "pending"))).all():
        old.status, old.decided_at = "superseded", now()
    bid = Bid(request_id=r.id, driver_id=user.id, amount=r.offered_fare, status="pending")
    db.add(bid)
    await db.flush()

    booking, ride, rejected_drivers = await confirm_booking(db, r, user.id, vehicle, r.offered_fare, bid)
    await db.commit()
    await announce_booking(db, r, booking, ride, user, vehicle, rejected_drivers)
    return booking_out(booking, ride=ride)


@router.post("/requests/{request_id}/bids", status_code=status.HTTP_201_CREATED)
async def counter_bid(request_id: int, body: CounterIn, user: User = Depends(require_verified_driver), db: AsyncSession = Depends(get_db)):
    """The driver proposes a different fare. The passenger decides."""
    check_cooldown(user)
    r, vehicle = await _driver_checks(db, user, request_id)
    if body.amount == r.offered_fare:
        raise HTTPException(422, "That is the offered fare. Use the accept endpoint instead")
    check_price_band(r.category, r.distance_km, body.amount)
    await ride_with_room(db, user.id, vehicle, r)  # fail early if the driver could not take the trip anyway

    # Enforce max 3 simultaneous pending counter-bids on other open requests
    other_pending = await db.scalar(
        select(func.count())
        .select_from(Bid)
        .join(RideRequest, RideRequest.id == Bid.request_id)
        .where(
            Bid.driver_id == user.id,
            Bid.status == "pending",
            Bid.request_id != r.id,
            RideRequest.status == "open",
            RideRequest.expires_at > now(),
        )
    )
    if other_pending >= MAX_PENDING_BIDS_PER_DRIVER:
        raise HTTPException(
            409,
            f"You can hold at most {MAX_PENDING_BIDS_PER_DRIVER} pending counter-bids at once. Withdraw one first.",
        )

    for old in (await db.scalars(select(Bid).where(Bid.request_id == r.id, Bid.driver_id == user.id, Bid.status == "pending"))).all():
        old.status, old.decided_at = "superseded", now()
    bid = Bid(request_id=r.id, driver_id=user.id, amount=body.amount)
    db.add(bid)
    await db.commit()
    await db.refresh(bid)
    out = bid_out(
        bid,
        user,
        vehicle,
        (await ratings.briefs(db, [user.id], ratings.DRIVER))[user.id],
        driver_verified=user.id in await verified_drivers(db, [user.id]),
    )
    await manager.send(r.passenger_id, "bid.countered", {**out, "offered_fare": r.offered_fare})
    return out
