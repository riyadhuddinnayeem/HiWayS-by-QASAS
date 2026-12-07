"""Reminders before a scheduled pickup.

A small background task (one per backend process) checks every minute for confirmed bookings whose
pickup time is within the next 30 minutes and tells the passenger and the driver once.
Delivery is a live event, like the other notifications: someone who is offline simply sees the time
in their lists. If you run several workers, run this task in only one of them.
"""

from __future__ import annotations

import asyncio
import logging
from datetime import timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import SessionLocal
from ..models import Booking, Ride
from . import scheduling
from .realtime import manager
from .serialize import aware, now

log = logging.getLogger("hiways.reminders")
STALE = timedelta(hours=1)  # do not remind about a pickup that was due more than an hour ago


async def send_due_reminders(db: AsyncSession) -> int:
    """Send and record every reminder that is due. Returns how many bookings were reminded."""
    t = now()
    due = (
        await db.scalars(
            select(Booking).where(
                Booking.status == "confirmed",
                Booking.reminded_at.is_(None),
                Booking.pickup_time.is_not(None),
                Booking.pickup_time <= t + scheduling.REMIND_BEFORE,
                Booking.pickup_time >= t - STALE,
            )
        )
    ).all()
    sent = []
    for b in due:
        ride = await db.get(Ride, b.ride_id)
        b.reminded_at = t
        sent.append((b, ride))
    await db.commit()  # record first: a failed push must never cause a second reminder
    for b, ride in sent:
        pickup = aware(b.pickup_time)
        minutes = max(0, round((pickup - t).total_seconds() / 60))
        payload = {"booking_id": b.id, "ride_id": b.ride_id, "pickup_time": pickup, "minutes": minutes}
        await manager.send(b.passenger_id, "booking.reminder", {**payload, "for": "passenger"})
        await manager.send(ride.driver_id, "booking.reminder", {**payload, "for": "driver"})
    return len(sent)


async def reminder_loop() -> None:
    interval = get_settings().reminder_interval
    while True:
        try:
            async with SessionLocal() as db:
                await send_due_reminders(db)
        except asyncio.CancelledError:
            raise
        except Exception:  # never let one bad run stop the reminders
            log.exception("reminder run failed")
        await asyncio.sleep(interval)
