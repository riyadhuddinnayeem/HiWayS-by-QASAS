from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user, require_driver
from ..models import Bid, RideRequest, User
from ..services import ratings
from ..services.bookings import announce_booking, confirm_booking
from ..services.realtime import manager
from ..services.serialize import aware, bid_out, booking_out, get_vehicle, now, verified_drivers

router = APIRouter(prefix="/api/bids", tags=["bids"])


async def _bid_and_request(db: AsyncSession, bid_id: int) -> tuple[Bid, RideRequest]:
    bid = await db.get(Bid, bid_id)
    if bid is None:
        raise HTTPException(404, "Bid not found")
    return bid, await db.get(RideRequest, bid.request_id)


@router.get("/mine")
async def my_bids(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    bids = (await db.scalars(select(Bid).where(Bid.driver_id == user.id).order_by(Bid.id.desc()).limit(100))).all()
    reqs = {r.id: r for r in (await db.scalars(select(RideRequest).where(RideRequest.id.in_([b.request_id for b in bids] or [0])))).all()}
    out = []
    for b in bids:
        r = reqs[b.request_id]
        out.append(
            bid_out(
                b,
                request={
                    "id": r.id,
                    "status": r.status,
                    "offered_fare": r.offered_fare,
                    "pickup": {"name": r.pickup_name, "lat": r.pickup_lat, "lng": r.pickup_lng},
                    "dropoff": {"name": r.drop_name, "lat": r.drop_lat, "lng": r.drop_lng},
                    "distance_km": r.distance_km,
                },
            )
        )
    return out


@router.post("/{bid_id}/withdraw")
async def withdraw(bid_id: int, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    bid, r = await _bid_and_request(db, bid_id)
    if bid.driver_id != user.id:
        raise HTTPException(404, "Bid not found")
    if bid.status != "pending":
        raise HTTPException(409, f"This bid is already {bid.status}")
    bid.status, bid.decided_at = "withdrawn", now()
    await db.commit()
    await manager.send(r.passenger_id, "bid.withdrawn", {"bid_id": bid.id, "request_id": r.id})
    return {"id": bid.id, "status": bid.status}


@router.post("/{bid_id}/accept")
async def accept_counter(bid_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """The passenger accepts a driver's counter-bid: the booking is confirmed at the bid price."""
    bid, r = await _bid_and_request(db, bid_id)
    if r.passenger_id != user.id:
        raise HTTPException(404, "Bid not found")
    if bid.status != "pending":
        raise HTTPException(409, f"This bid is already {bid.status}")
    if r.status != "open" or aware(r.expires_at) <= now():
        raise HTTPException(409, "This request is no longer open")

    driver = await db.get(User, bid.driver_id)
    vehicle = await get_vehicle(db, bid.driver_id)
    if driver is None or not driver.is_active or not driver.is_driver or vehicle is None:
        raise HTTPException(409, "This driver is no longer available")

    booking, ride, rejected_drivers = await confirm_booking(db, r, driver.id, vehicle, bid.amount, bid)
    await db.commit()
    await announce_booking(db, r, booking, ride, driver, vehicle, rejected_drivers)
    stars = (await ratings.briefs(db, [driver.id], ratings.DRIVER))[driver.id]
    is_verified = driver.id in await verified_drivers(db, [driver.id])
    return booking_out(booking, ride=ride, driver=driver, vehicle=vehicle, driver_rating=stars, driver_verified=is_verified)


@router.post("/{bid_id}/reject")
async def reject_counter(bid_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """The passenger rejects a counter-bid. Their original offer stays open for this or other drivers."""
    bid, r = await _bid_and_request(db, bid_id)
    if r.passenger_id != user.id:
        raise HTTPException(404, "Bid not found")
    if bid.status != "pending":
        raise HTTPException(409, f"This bid is already {bid.status}")
    bid.status, bid.decided_at = "rejected", now()
    await db.commit()
    await manager.send(bid.driver_id, "bid.rejected", {"bid_id": bid.id, "request_id": r.id, "reason": "passenger rejected the counter-bid", "offered_fare": r.offered_fare})
    return {"id": bid.id, "status": bid.status, "request_status": r.status}
