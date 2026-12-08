from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user
from ..models import Booking, ChatMessage, Ride, User
from ..services.realtime import manager
from ..services.serialize import aware, first_name, now

router = APIRouter(prefix="/api/bookings", tags=["chat"])

ACTIVE_CHAT_STATUSES = ("confirmed", "onboard")
CONTACT_REVEAL_WINDOW_HOURS = 24


class ChatMessageIn(BaseModel):
    body: str = Field(min_length=1, max_length=1000)
    is_quick_reply: bool = False


def _mask_phone(phone: str | None) -> str | None:
    if not phone:
        return None
    s = phone.strip()
    if len(s) <= 5:
        return "*" * len(s)
    return f"{s[:3]}{'*' * (len(s) - 5)}{s[-2:]}"


def _chat_out(msg: ChatMessage, sender: User | None) -> dict:
    return {
        "id": msg.id,
        "booking_id": msg.booking_id,
        "sender_id": msg.sender_id,
        "sender_name": first_name(sender),
        "body": msg.body,
        "is_quick_reply": msg.is_quick_reply,
        "read_at": aware(msg.read_at),
        "created_at": aware(msg.created_at),
    }


async def _get_booking_and_ride(db: AsyncSession, booking_id: int, user: User) -> tuple[Booking, Ride]:
    booking = await db.get(Booking, booking_id)
    if booking is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Booking not found")
    ride = await db.get(Ride, booking.ride_id)
    if ride is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Ride not found")
    if user.id not in (booking.passenger_id, ride.driver_id):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Only the passenger or driver of this booking may access it")
    return booking, ride


@router.get("/{booking_id}/chat")
async def list_chat_messages(
    booking_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    booking, _ = await _get_booking_and_ride(db, booking_id, user)
    if booking.status not in ACTIVE_CHAT_STATUSES:
        raise HTTPException(
            status.HTTP_409_CONFLICT,
            "Chat is only available while a booking is confirmed or onboard",
        )
    msgs = (
        await db.scalars(
            select(ChatMessage)
            .where(ChatMessage.booking_id == booking.id)
            .order_by(ChatMessage.created_at.asc(), ChatMessage.id.asc())
        )
    ).all()
    sender_ids = {m.sender_id for m in msgs}
    senders = (
        {u.id: u for u in (await db.scalars(select(User).where(User.id.in_(sender_ids)))).all()}
        if sender_ids
        else {}
    )
    return [_chat_out(m, senders.get(m.sender_id)) for m in msgs]


@router.post("/{booking_id}/chat", status_code=status.HTTP_201_CREATED)
async def send_chat_message(
    booking_id: int,
    body: ChatMessageIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    booking, ride = await _get_booking_and_ride(db, booking_id, user)
    if booking.status not in ACTIVE_CHAT_STATUSES:
        raise HTTPException(
            status.HTTP_409_CONFLICT,
            "Chat is only available while a booking is confirmed or onboard",
        )
    text_body = body.body.strip()
    if not text_body:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "Message body cannot be blank")

    msg = ChatMessage(
        booking_id=booking.id,
        sender_id=user.id,
        body=text_body,
        is_quick_reply=body.is_quick_reply,
    )
    db.add(msg)
    await db.commit()
    await db.refresh(msg)

    payload = _chat_out(msg, user)
    await manager.send_many([booking.passenger_id, ride.driver_id], "chat.message", payload)
    return payload


@router.get("/{booking_id}/contact")
async def get_booking_contact(
    booking_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Time-boxed phone reveal: visible while confirmed/onboard or within 24h of completion; masked otherwise."""
    booking, ride = await _get_booking_and_ride(db, booking_id, user)
    is_passenger = user.id == booking.passenger_id
    counterpart_id = ride.driver_id if is_passenger else booking.passenger_id
    counterpart_role = "driver" if is_passenger else "passenger"
    counterpart = await db.get(User, counterpart_id)

    revealed = False
    reason = "masked"
    if booking.status in ACTIVE_CHAT_STATUSES:
        revealed = True
        reason = "active_booking"
    elif booking.status == "completed":
        completed_ref = aware(booking.alight_time) or aware(ride.completed_at) or aware(booking.created_at)
        if completed_ref is not None and (now() - completed_ref) <= timedelta(hours=CONTACT_REVEAL_WINDOW_HOURS):
            revealed = True
            reason = "within_24h_completion"
        else:
            reason = "expired_24h_window"
    else:
        reason = "booking_not_active"

    raw_phone = counterpart.phone if counterpart else None
    return {
        "booking_id": booking.id,
        "status": booking.status,
        "counterpart": {
            "id": counterpart.id if counterpart else counterpart_id,
            "first_name": first_name(counterpart),
            "role": counterpart_role,
        },
        "phone_revealed": revealed,
        "phone": raw_phone if revealed else _mask_phone(raw_phone),
        "reason": reason,
    }
