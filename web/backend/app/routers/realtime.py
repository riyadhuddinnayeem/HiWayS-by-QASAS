from datetime import timedelta
import secrets

from fastapi import APIRouter, Depends, WebSocket, WebSocketDisconnect
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import SessionLocal, get_db
from ..deps import get_current_user
from ..models import User, WsTicket
from ..security import decode_access_token
from ..services.realtime import manager
from ..services.serialize import aware, get_vehicle, now

router = APIRouter(tags=["realtime"])

WS_TICKET_TTL_SECONDS = 30


@router.post("/api/ws/ticket")
async def issue_ws_ticket(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Issue a 30-second single-use opaque ticket for WebSocket authentication."""
    ticket_value = secrets.token_urlsafe(32)
    expires_at = now() + timedelta(seconds=WS_TICKET_TTL_SECONDS)
    row = WsTicket(user_id=user.id, ticket=ticket_value, expires_at=expires_at)
    db.add(row)
    await db.commit()
    return {
        "ticket": ticket_value,
        "expires_in": WS_TICKET_TTL_SECONDS,
        "expires_at": aware(expires_at),
    }


async def _consume_ws_ticket(db: AsyncSession, ticket: str) -> int | None:
    """Atomically consume a single-use WS ticket if valid and unexpired."""
    row = await db.scalar(select(WsTicket).where(WsTicket.ticket == ticket))
    if row is None or row.used_at is not None:
        return None
    expires = aware(row.expires_at)
    if expires is None or expires <= now():
        return None
    res = await db.execute(
        update(WsTicket)
        .where(WsTicket.id == row.id, WsTicket.used_at.is_(None))
        .values(used_at=now())
    )
    await db.commit()
    if res.rowcount != 1:
        return None
    return row.user_id


@router.websocket("/ws")
async def websocket_endpoint(ws: WebSocket, ticket: str = "", token: str = ""):
    """Live events for the signed-in user.

    Preferred auth: ``/ws?ticket=<opaque-30s-single-use-ticket>`` issued by ``POST /api/ws/ticket``.
    Backwards-compatible auth: ``/ws?token=<jwt>``.
    Send ``ping`` to get ``pong``.
    """
    user_id: int | None = None
    category: str | None = None

    async with SessionLocal() as db:
        if ticket:
            user_id = await _consume_ws_ticket(db, ticket)
        elif token:
            user_id = decode_access_token(token)

        if user_id is not None:
            user = await db.get(User, user_id)
            if user is None or not user.is_active:
                user_id = None
            elif user.is_driver:
                vehicle = await get_vehicle(db, user.id)
                category = vehicle.category if vehicle else None

    if user_id is None:
        await ws.close(code=4401)  # not authenticated
        return

    await ws.accept()
    manager.register(user_id, ws, category)
    await ws.send_json({"type": "hello", "data": {"user_id": user_id}})
    try:
        while True:
            message = await ws.receive_text()
            if message.strip().lower() == "ping":
                await ws.send_text("pong")
    except WebSocketDisconnect:
        pass
    finally:
        manager.unregister(user_id, ws)
