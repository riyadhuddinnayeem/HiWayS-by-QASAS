from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user, require_permission
from ..models import Booking, Rating, Ride, RideRequest, User
from ..schemas import RatingIn, RatingVisibilityIn
from ..services import ratings as rules
from ..services.realtime import manager
from ..services.serialize import aware, first_name, now

router = APIRouter(prefix="/api", tags=["ratings"])


async def _trip(db: AsyncSession, booking_id: int, user: User) -> tuple[Booking, Ride]:
    """The booking and its ride, for someone who is part of the trip. Anyone else gets 404 (the trip is not revealed)."""
    bk = await db.get(Booking, booking_id)
    ride = await db.get(Ride, bk.ride_id) if bk else None
    if bk is None or ride is None or user.id not in (bk.passenger_id, ride.driver_id):
        raise HTTPException(404, "Booking not found")
    return bk, ride


async def _mine(db: AsyncSession, booking_id: int, user_id: int) -> Rating | None:
    return await db.scalar(select(Rating).where(Rating.booking_id == booking_id, Rating.rater_id == user_id))


@router.post("/bookings/{booking_id}/rating", status_code=201)
async def rate_trip(booking_id: int, body: RatingIn, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Rate the other person on a finished trip. Once per person per trip; it cannot be changed afterwards."""
    bk, ride = await _trip(db, booking_id, user)
    role, other, reason = rules.check_can_rate(bk, ride, user.id, already=await _mine(db, bk.id, user.id) is not None)
    if reason:
        raise HTTPException(409, reason)
    rating = Rating(booking_id=bk.id, ride_id=ride.id, rater_id=user.id, ratee_id=other, ratee_role=role, stars=body.stars, comment=body.comment)
    db.add(rating)
    try:
        await db.commit()
    except IntegrityError:  # two requests at the same moment: the database allows one rating per person per trip
        await db.rollback()
        raise HTTPException(409, "You have already rated this trip") from None
    await manager.send(other, "rating.received", {"booking_id": bk.id, "stars": body.stars, "as": role})
    return rules.rating_out(rating)


@router.get("/bookings/{booking_id}/rating")
async def trip_rating(booking_id: int, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """What this person may do about rating this trip: whether they can, who they would rate, and what they gave."""
    bk, ride = await _trip(db, booking_id, user)
    mine = await _mine(db, bk.id, user.id)
    role, _, reason = rules.check_can_rate(bk, ride, user.id, already=mine is not None)
    return {"rate": role, "can_rate": reason is None, "reason": reason, "mine": rules.rating_out(mine) if mine else None, "deadline": rules.deadline(bk)}


@router.get("/ratings/pending")
async def pending(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Finished trips this person has not rated yet and can still rate, newest first."""
    since = now() - rules.RATING_WINDOW
    rows = (
        await db.execute(
            select(Booking, Ride, RideRequest)
            .join(Ride, Ride.id == Booking.ride_id)
            .join(RideRequest, RideRequest.id == Booking.request_id)
            .where(
                Booking.status == "completed",
                Booking.alight_time.is_not(None),
                Booking.alight_time >= since,
                or_(Booking.passenger_id == user.id, Ride.driver_id == user.id),
            )
            .order_by(Booking.alight_time.desc())
            .limit(100)
        )
    ).all()
    done = await rules.given_by(db, user.id, [b.id for b, _, _ in rows])
    todo = [(b, r, q) for b, r, q in rows if b.id not in done]
    others = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_([r.driver_id if b.passenger_id == user.id else b.passenger_id for b, r, _ in todo] or [0])))).all()}
    out = []
    for b, r, q in todo[:50]:
        as_passenger = b.passenger_id == user.id
        other = others.get(r.driver_id if as_passenger else b.passenger_id)
        out.append(
            {
                "booking_id": b.id,
                "ride_id": r.id,
                "rate": rules.DRIVER if as_passenger else rules.PASSENGER,
                "person": {"id": other.id if other else None, "first_name": first_name(other)},
                "pickup_name": q.pickup_name,
                "drop_name": q.drop_name,
                "alight_time": aware(b.alight_time),
                "deadline": rules.deadline(b),
            }
        )
    return out


@router.get("/ratings/me")
async def my_ratings(limit: int = Query(default=20, ge=1, le=100), offset: int = Query(default=0, ge=0), user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """My ratings as a driver and as a passenger, and the ratings (with comments) other people gave me."""
    where = (Rating.ratee_id == user.id, Rating.is_hidden.is_(False))
    total = await db.scalar(select(func.count(Rating.id)).where(*where)) or 0
    rows = (await db.scalars(select(Rating).where(*where).order_by(Rating.id.desc()).limit(limit).offset(offset))).all()
    raters = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_([r.rater_id for r in rows] or [0])))).all()}
    return {
        "as_driver": await rules.summary(db, user.id, rules.DRIVER),
        "as_passenger": await rules.summary(db, user.id, rules.PASSENGER),
        "total": total,
        "received": [rules.rating_out(r, **{"as": r.ratee_role, "from": {"first_name": first_name(raters.get(r.rater_id))}}) for r in rows],
    }


@router.get("/users/{user_id}/ratings")
async def user_ratings(user_id: int, _: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """What other people may see about someone: only the averages, never the comments."""
    person = await db.get(User, user_id)
    if person is None or not person.is_active:
        raise HTTPException(404, "User not found")
    return {
        "user": {"id": person.id, "first_name": first_name(person)},
        "as_driver": await rules.summary(db, person.id, rules.DRIVER),
        "as_passenger": await rules.summary(db, person.id, rules.PASSENGER),
    }


# ------------------------------------------------------------------ moderation (admin)


@router.get("/admin/ratings")
async def admin_ratings(
    hidden: bool | None = None,
    max_stars: int | None = Query(default=None, ge=1, le=5, description="Only ratings with at most this many stars"),
    with_comment: bool | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _: User = Depends(require_permission("moderate_ratings")),
    db: AsyncSession = Depends(get_db),
):
    conds = []
    if hidden is not None:
        conds.append(Rating.is_hidden.is_(hidden))
    if max_stars is not None:
        conds.append(Rating.stars <= max_stars)
    if with_comment:
        conds.append(Rating.comment.is_not(None))
    total = await db.scalar(select(func.count(Rating.id)).where(*conds)) or 0
    rows = (await db.scalars(select(Rating).where(*conds).order_by(Rating.id.desc()).limit(limit).offset(offset))).all()
    people = {u.id: u for u in (await db.scalars(select(User).where(User.id.in_([i for r in rows for i in (r.rater_id, r.ratee_id)] or [0])))).all()}

    def who(uid: int) -> dict:
        u = people.get(uid)
        return {"id": uid, "name": u.full_name if u else None, "username": u.username if u else None}

    return {
        "total": total,
        "items": [
            rules.rating_out(r, **{"as": r.ratee_role, "rater": who(r.rater_id), "ratee": who(r.ratee_id), "is_hidden": r.is_hidden, "hidden_reason": r.hidden_reason, "hidden_at": aware(r.hidden_at)})
            for r in rows
        ],
    }


@router.post("/admin/ratings/{rating_id}/visibility")
async def set_visibility(rating_id: int, body: RatingVisibilityIn, admin: User = Depends(require_permission("moderate_ratings")), db: AsyncSession = Depends(get_db)):
    """Hide a rating (it stops counting and is not shown) or show it again."""
    r = await db.get(Rating, rating_id)
    if r is None:
        raise HTTPException(404, "Rating not found")
    r.is_hidden = body.hidden
    r.hidden_reason = body.reason if body.hidden else None
    r.hidden_by = admin.id if body.hidden else None
    r.hidden_at = now() if body.hidden else None
    await db.commit()
    return rules.rating_out(r, **{"as": r.ratee_role, "is_hidden": r.is_hidden, "hidden_reason": r.hidden_reason, "hidden_at": aware(r.hidden_at)})
