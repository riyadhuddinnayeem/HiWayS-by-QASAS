"""Pickup scheduling rules. Pure functions, so they are easy to test.

A request either wants a pickup *as soon as possible* (no pickup time) or at a chosen time.
Times are stored in UTC. A time sent without a zone is read as Bangladesh time (UTC+6, no daylight saving).

How scheduling and rides fit together
-------------------------------------
* A ride has a planned start (``starts_at``): the pickup time of the booking that created it, or the
  moment it was created for an as-soon-as-possible booking.
* A new booking joins a driver's ride only when the times fit (``ride_fits``). Otherwise it gets a
  ride of its own, so one driver can hold several rides on different days or hours.
* Only ONE ride per driver can be in progress at a time.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone

BDT = timezone(timedelta(hours=6))

MIN_LEAD = timedelta(minutes=10)  # a scheduled pickup must be at least this far away
MAX_AHEAD = timedelta(days=14)  # ...and at most this far
GRACE_AFTER_PICKUP = timedelta(minutes=15)  # a scheduled request stays open until this long after its time
JOIN_WINDOW = timedelta(hours=2)  # bookings within this window of a waiting ride's start share that ride
ASAP_SLACK = timedelta(minutes=30)  # a moving ride also takes pickups due within this time
START_EARLY = timedelta(hours=3)  # a driver may start a scheduled ride up to this long before it is due
REMIND_BEFORE = timedelta(minutes=30)  # reminders go out this long before a scheduled pickup


def to_utc(dt: datetime) -> datetime:
    """A time without a zone is Bangladesh time; everything is returned in UTC."""
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=BDT)
    return dt.astimezone(timezone.utc)


def check_pickup_time(pickup: datetime, now: datetime) -> None:
    """Raise ValueError (with a message for the user) when the pickup time cannot be booked."""
    if pickup < now + MIN_LEAD:
        raise ValueError("Choose a pickup time at least 10 minutes from now, or leave it empty for as soon as possible")
    if pickup > now + MAX_AHEAD:
        raise ValueError("You can book at most 14 days ahead")


def request_expiry(pickup: datetime | None, expires_in_minutes: int, now: datetime) -> datetime:
    """Scheduled requests stay open until shortly after their pickup time; the others for the time chosen."""
    if pickup is not None:
        return pickup + GRACE_AFTER_PICKUP
    return now + timedelta(minutes=expires_in_minutes)


def ride_fits(status: str, starts_at: datetime, pickup: datetime | None, now: datetime) -> bool:
    """Can a request with this pickup time share the ride?"""
    if status == "in_progress":
        return pickup is None or pickup <= now + ASAP_SLACK
    return abs((pickup or now) - starts_at) <= JOIN_WINDOW


def can_start(starts_at: datetime, now: datetime) -> bool:
    return now >= starts_at - START_EARLY


def when_text(dt: datetime) -> str:
    """For messages: 'Tue 11 Nov, 08:00 (Bangladesh time)'."""
    return f"{dt.astimezone(BDT):%a %d %b, %H:%M} (Bangladesh time)"
