"""Real-time events over WebSockets.

Connections are kept in memory, so this works for ONE backend process. To run several
workers, replace ``send`` with a publish to Redis or PostgreSQL LISTEN/NOTIFY.
Delivery is best effort: the REST API is always the source of truth, a client that was
offline simply reloads its lists.
"""

from __future__ import annotations

import logging
from collections import defaultdict
from datetime import datetime, timezone
from typing import Any, Iterable

from fastapi.encoders import jsonable_encoder

log = logging.getLogger("hiways.realtime")


class ConnectionManager:
    def __init__(self) -> None:
        self._sockets: dict[int, set[Any]] = defaultdict(set)
        self._driver_category: dict[int, str | None] = {}

    # ---- connection bookkeeping ----
    def register(self, user_id: int, ws: Any, driver_category: str | None = None) -> None:
        self._sockets[user_id].add(ws)
        if driver_category:
            self._driver_category[user_id] = driver_category

    def unregister(self, user_id: int, ws: Any) -> None:
        sockets = self._sockets.get(user_id)
        if sockets:
            sockets.discard(ws)
            if not sockets:
                self._sockets.pop(user_id, None)
                self._driver_category.pop(user_id, None)

    def set_driver_category(self, user_id: int, category: str | None) -> None:
        if user_id in self._sockets:
            self._driver_category[user_id] = category

    def online_users(self) -> list[int]:
        return list(self._sockets)

    # ---- sending ----
    async def send(self, user_id: int, event_type: str, data: dict | None = None) -> None:
        # jsonable_encoder: payloads contain datetimes, which a real WebSocket cannot send as-is
        event = jsonable_encoder({"type": event_type, "data": data or {}, "ts": datetime.now(timezone.utc)})
        for ws in list(self._sockets.get(user_id, ())):
            try:
                await ws.send_json(event)
            except Exception:  # dead socket: drop it, never break the request that triggered the event
                log.warning("dropping websocket of user %s after a send error", user_id, exc_info=True)
                self.unregister(user_id, ws)

    async def send_many(self, user_ids: Iterable[int], event_type: str, data: dict | None = None) -> None:
        for uid in set(user_ids):
            await self.send(uid, event_type, data)

    async def notify_drivers(self, category: str, event_type: str, data: dict | None = None, exclude: int | None = None) -> None:
        targets = [uid for uid, cat in self._driver_category.items() if cat == category and uid != exclude]
        await self.send_many(targets, event_type, data)


manager = ConnectionManager()
