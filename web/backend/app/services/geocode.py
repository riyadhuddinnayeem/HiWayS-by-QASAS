"""Place search and reverse lookup through a Nominatim-compatible geocoder (OpenStreetMap by default).

Being a good citizen of the public server matters: we send an identifying User-Agent, never call it
more than about once a second (all users share one queue), and cache answers. Users never talk to the
geocoder directly. If it is down, busy or disabled the API answers 503 and the website falls back to
its built-in city list.
"""

from __future__ import annotations

import asyncio
import re
import time
from collections import OrderedDict, defaultdict, deque
from typing import Any

import httpx

from ..config import get_settings


class GeocoderUnavailable(Exception):
    """The geocoder is disabled, busy or failing."""


# ---------------------------------------------------------------------------- upstream call

_lock = asyncio.Lock()
_last_call = 0.0
_waiting = 0
MAX_WAITING = 8  # beyond this many queued lookups we refuse instead of making users wait


async def _fetch(path: str, params: dict[str, Any]) -> Any:
    """One throttled GET to the geocoder. Tests replace this function."""
    global _last_call, _waiting
    settings = get_settings()
    if not settings.geocoder_enabled:
        raise GeocoderUnavailable("disabled")
    if _waiting >= MAX_WAITING:
        raise GeocoderUnavailable("busy")
    _waiting += 1
    try:
        async with _lock:
            wait = settings.geocoder_min_interval - (time.monotonic() - _last_call)
            if wait > 0:
                await asyncio.sleep(wait)
            _last_call = time.monotonic()
            query = {
                **params,
                "format": "jsonv2",
                "accept-language": "en,bn",
                "viewbox": "88.00,26.75,92.75,20.34",
                "bounded": 1,
            }
            if settings.geocoder_email:
                query["email"] = settings.geocoder_email
            try:
                async with httpx.AsyncClient(timeout=settings.geocoder_timeout, headers={"User-Agent": settings.geocoder_user_agent}) as client:
                    resp = await client.get(f"{settings.geocoder_url.rstrip('/')}/{path}", params=query)
                    resp.raise_for_status()
                    return resp.json()
            except (httpx.HTTPError, ValueError) as exc:
                raise GeocoderUnavailable(str(exc)) from exc
    finally:
        _waiting -= 1


# ---------------------------------------------------------------------------- cache


class _Cache:
    def __init__(self, size: int) -> None:
        self.size = size
        self._data: OrderedDict[str, tuple[float, Any]] = OrderedDict()

    def get(self, key: str) -> tuple[bool, Any]:
        item = self._data.get(key)
        if item is None or item[0] < time.monotonic():
            self._data.pop(key, None)
            return False, None
        self._data.move_to_end(key)
        return True, item[1]

    def put(self, key: str, value: Any, ttl: float) -> None:
        self._data[key] = (time.monotonic() + ttl, value)
        self._data.move_to_end(key)
        while len(self._data) > self.size:
            self._data.popitem(last=False)

    def clear(self) -> None:
        self._data.clear()


cache = _Cache(2000)
SEARCH_TTL = 24 * 3600
REVERSE_TTL = 7 * 24 * 3600

# ---------------------------------------------------------------------------- normalising results

_DETAIL_SKIP = re.compile(r"^\d+$")  # postcodes


def _split(display_name: str) -> list[str]:
    return [p.strip() for p in display_name.split(",") if p.strip() and not _DETAIL_SKIP.match(p.strip()) and p.strip().lower() != "bangladesh"]


def _normalize(item: dict) -> dict | None:
    try:
        lat, lng = float(item["lat"]), float(item["lon"])
    except (KeyError, TypeError, ValueError):
        return None
    parts = _split(item.get("display_name", ""))
    name = (item.get("name") or (parts[0] if parts else "")).strip()
    if not name:
        return None
    detail_parts = [p for p in parts if p != name][:3]
    address = item.get("address") if isinstance(item.get("address"), dict) else {}
    return {
        "name": name[:120],
        "detail": ", ".join(detail_parts),
        "lat": round(lat, 6),
        "lng": round(lng, 6),
        "kind": item.get("type") or item.get("category") or "place",
        "country": (address.get("country_code") or "").lower() or None,
    }


# ---------------------------------------------------------------------------- public API


def _clean(q: str) -> str:
    return re.sub(r"\s+", " ", q).strip()


async def search(q: str, limit: int = 6) -> list[dict]:
    q = _clean(q)
    key = f"s:{q.lower()}:{limit}"
    hit, value = cache.get(key)
    if hit:
        return value
    raw = await _fetch(
        "search",
        {"q": q, "countrycodes": get_settings().geocoder_country, "limit": limit, "addressdetails": 1, "dedupe": 1},
    )
    results: list[dict] = []
    seen: set[tuple[float, float]] = set()
    for item in raw if isinstance(raw, list) else []:
        place = _normalize(item)
        if place is None:
            continue
        spot = (round(place["lat"], 2), round(place["lng"], 2))
        if spot in seen:
            continue
        seen.add(spot)
        results.append(place)
    cache.put(key, results, SEARCH_TTL)
    return results


async def reverse(lat: float, lng: float) -> dict | None:
    """The named place at a point, or None when the point is not on a named place (for example open water)."""
    key = f"r:{lat:.3f}:{lng:.3f}"
    hit, value = cache.get(key)
    if hit:
        return value
    raw = await _fetch("reverse", {"lat": lat, "lon": lng, "zoom": 14, "addressdetails": 1})
    place = None
    if isinstance(raw, dict) and "error" not in raw:
        place = _normalize({**raw, "lat": raw.get("lat", lat), "lon": raw.get("lon", lng)})
        if place:
            place["lat"], place["lng"] = lat, lng  # keep the point the user clicked
    cache.put(key, place, REVERSE_TTL)
    return place


# ---------------------------------------------------------------------------- per-user throttle

_calls: dict[int, deque[float]] = defaultdict(deque)
USER_LIMIT = 40  # lookups
USER_WINDOW = 60.0  # per minute


def user_allowed(user_id: int) -> bool:
    now = time.monotonic()
    q = _calls[user_id]
    while q and q[0] < now - USER_WINDOW:
        q.popleft()
    if len(q) >= USER_LIMIT:
        return False
    q.append(now)
    return True
