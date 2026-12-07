"""Ratings: the rules in one place, and the summaries other parts of the API show next to people's names.

After a trip is finished (the passenger was dropped off) each side may rate the other ONCE, 1 to 5 stars with an
optional short comment. The passenger rates the driver, the driver rates the passenger. A rating cannot be edited.
It can be given for RATING_WINDOW after the drop-off. Hidden ratings (moderation) never count.
Only the average and the count of ratings are shown to other people; comments are seen by the person rated.
"""

from __future__ import annotations

from datetime import datetime, timedelta

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..models import Booking, Rating, Ride
from .serialize import aware, now

RATING_WINDOW = timedelta(days=14)  # how long after the drop-off a rating can still be given
DRIVER, PASSENGER = "driver", "passenger"
EMPTY = {"avg": None, "count": 0}


def brief(avg: float | None, count: int) -> dict:
    """The small form shown beside a name: {"avg": 4.6, "count": 12}. avg is None when nobody has rated yet."""
    return {"avg": round(float(avg), 1) if count and avg is not None else None, "count": int(count)}


async def briefs(db: AsyncSession, user_ids, role: str) -> dict[int, dict]:
    """Rating of each user in one role (driver or passenger), for many users in one query. Every id gets an entry."""
    ids = sorted({i for i in user_ids if i is not None})
    out = {i: dict(EMPTY) for i in ids}
    if not ids:
        return out
    rows = await db.execute(
        select(Rating.ratee_id, func.count(Rating.id), func.avg(Rating.stars))
        .where(Rating.ratee_id.in_(ids), Rating.ratee_role == role, Rating.is_hidden.is_(False))
        .group_by(Rating.ratee_id)
    )
    for uid, count, avg in rows.all():
        out[uid] = brief(avg, count)
    return out


async def summary(db: AsyncSession, user_id: int, role: str) -> dict:
    """Average, count and how many ratings of each star count, for one user in one role."""
    rows = await db.execute(
        select(Rating.stars, func.count(Rating.id))
        .where(Rating.ratee_id == user_id, Rating.ratee_role == role, Rating.is_hidden.is_(False))
        .group_by(Rating.stars)
    )
    dist = {str(n): 0 for n in range(1, 6)}
    for stars, count in rows.all():
        dist[str(stars)] = count
    total = sum(dist.values())
    avg = sum(int(k) * v for k, v in dist.items()) / total if total else None
    return {**brief(avg, total), "distribution": dist}


async def given_by(db: AsyncSession, rater_id: int, booking_ids) -> dict[int, int]:
    """booking id -> stars that this person already gave."""
    ids = list(booking_ids)
    if not ids:
        return {}
    rows = await db.execute(select(Rating.booking_id, Rating.stars).where(Rating.rater_id == rater_id, Rating.booking_id.in_(ids)))
    return {b: s for b, s in rows.all()}


def deadline(booking: Booking) -> datetime | None:
    done = aware(booking.alight_time)
    return done + RATING_WINDOW if done else None


def check_can_rate(booking: Booking, ride: Ride, user_id: int, already: bool) -> tuple[str, int, str | None]:
    """Who this user would rate on this booking: returns (role of the person rated, their id, reason it is not allowed).
    A user who is not part of the trip gets reason "not_part"."""
    if user_id == booking.passenger_id:
        role, other = DRIVER, ride.driver_id
    elif user_id == ride.driver_id:
        role, other = PASSENGER, booking.passenger_id
    else:
        return "", 0, "not_part"
    if booking.status != "completed":
        return role, other, "The trip is not finished yet. You can rate after the passenger has been dropped off"
    due = deadline(booking)
    if due is not None and now() > due:
        return role, other, f"The {RATING_WINDOW.days}-day period for rating this trip is over"
    if already:
        return role, other, "You have already rated this trip"
    return role, other, None


def rating_out(r: Rating, **extra) -> dict:
    return {"id": r.id, "booking_id": r.booking_id, "stars": r.stars, "comment": r.comment, "created_at": aware(r.created_at), **extra}
