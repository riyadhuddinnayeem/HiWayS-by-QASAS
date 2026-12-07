from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user
from ..models import Booking, Dispute, RentalBooking, Ride, User
from ..services.serialize import aware

router = APIRouter(prefix="/api/disputes", tags=["disputes"])


class DisputeCreateIn(BaseModel):
    booking_id: int | None = None
    rental_id: int | None = None
    against_user_id: int | None = None
    category: Literal["fare", "safety", "lost_item", "behavior", "collusion_flag", "other"]
    description: str = Field(min_length=5, max_length=2000)


def dispute_out(d: Dispute) -> dict:
    return {
        "id": d.id,
        "booking_id": d.booking_id,
        "rental_id": d.rental_id,
        "reporter_id": d.reporter_id,
        "against_user_id": d.against_user_id,
        "category": d.category,
        "description": d.description,
        "status": d.status,
        "resolution_note": d.resolution_note,
        "resolved_by": d.resolved_by,
        "resolved_at": aware(d.resolved_at),
        "created_at": aware(d.created_at),
    }


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_dispute(
    body: DisputeCreateIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    against_user_id = body.against_user_id

    if body.booking_id is not None:
        booking = await db.get(Booking, body.booking_id)
        if booking is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Booking not found")
        ride = await db.get(Ride, booking.ride_id)
        driver_id = ride.driver_id if ride else None
        if user.id not in (booking.passenger_id, driver_id):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "You are not a participant on this booking")
        if against_user_id is None:
            against_user_id = driver_id if user.id == booking.passenger_id else booking.passenger_id

    if body.rental_id is not None:
        rental = await db.get(RentalBooking, body.rental_id)
        if rental is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Rental booking not found")
        if user.id not in (rental.rider_id, rental.driver_id):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "You are not a participant on this rental")
        if against_user_id is None:
            against_user_id = rental.driver_id if user.id == rental.rider_id else rental.rider_id

    dispute = Dispute(
        booking_id=body.booking_id,
        rental_id=body.rental_id,
        reporter_id=user.id,
        against_user_id=against_user_id,
        category=body.category,
        description=body.description.strip(),
        status="open",
    )
    db.add(dispute)
    await db.commit()
    await db.refresh(dispute)
    return dispute_out(dispute)


@router.get("/mine")
async def list_my_disputes(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.scalars(
            select(Dispute)
            .where(or_(Dispute.reporter_id == user.id, Dispute.against_user_id == user.id))
            .order_by(Dispute.created_at.desc(), Dispute.id.desc())
        )
    ).all()
    return [dispute_out(d) for d in rows]
