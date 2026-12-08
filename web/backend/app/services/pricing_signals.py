"""Live & calendar pricing signals for the 7-Factor Bangladesh Dynamic Pricing Model (BD-DPM)."""

from __future__ import annotations

import time
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone

import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..models import PricingOverride
from . import geo

BST = timezone(timedelta(hours=6))

# 15-minute Open-Meteo grid cache: {(round(lat, 1), round(lng, 1)): (expires_monotonic, weather_dict)}
_WEATHER_CACHE: dict[tuple[float, float], tuple[float, dict]] = {}
WEATHER_CACHE_TTL = 15 * 60

# Metro bounding boxes for directional Eid & weekend rush
DHAKA_METRO = (23.62, 23.98, 90.22, 90.56)
CTG_METRO = (22.18, 22.48, 91.68, 91.96)

# Destination Hub Tiers (lat, lng, radius_km)
TIER1_HUBS: list[tuple[str, float, float, float]] = [
    ("Dhaka", 23.8103, 90.4125, 25.0),
    ("Chattogram", 22.3569, 91.7832, 22.0),
    ("Sylhet", 24.8949, 91.8687, 18.0),
    ("Rajshahi", 24.3745, 88.6042, 18.0),
    ("Khulna", 22.8456, 89.5403, 18.0),
    ("Cox's Bazar", 21.4272, 92.0058, 18.0),
    ("Bogura", 24.8465, 89.3773, 16.0),
    ("Cumilla", 23.4607, 91.1809, 16.0),
]

TIER2_DISTRICTS: list[tuple[str, float, float, float]] = [
    ("Barishal", 22.7010, 90.3535, 16.0),
    ("Rangpur", 25.7439, 89.2752, 16.0),
    ("Mymensingh", 24.7471, 90.4203, 16.0),
    ("Jashore", 23.1664, 89.2081, 15.0),
    ("Dinajpur", 25.6279, 88.6332, 15.0),
    ("Tangail", 24.2513, 89.9167, 15.0),
    ("Faridpur", 23.6070, 89.8429, 15.0),
    ("Feni", 23.0159, 91.3976, 14.0),
    ("Noakhali", 22.8696, 91.0995, 15.0),
    ("Pabna", 24.0064, 89.2372, 15.0),
    ("Kushtia", 23.9013, 89.1205, 15.0),
    ("Gazipur", 23.9999, 90.4203, 15.0),
    ("Narayanganj", 23.6238, 90.5000, 12.0),
    ("Brahmanbaria", 23.9571, 91.1119, 14.0),
    ("Sirajganj", 24.4534, 89.7007, 14.0),
]

# Approximate Eid-ul-Fitr & Eid-ul-Adha dates (moon-sighting adjustable via PricingOverride scope="eid_date")
DEFAULT_EID_DATES: list[date] = [
    date(2025, 3, 31),
    date(2025, 6, 7),
    date(2026, 3, 21),
    date(2026, 5, 28),
    date(2027, 3, 10),
    date(2027, 5, 17),
]

# Fixed Bangladesh public holidays (month, day, label)
BD_PUBLIC_HOLIDAYS: dict[tuple[int, int], str] = {
    (2, 21): "International Mother Language Day",
    (3, 26): "Independence Day",
    (5, 1): "May Day",
    (12, 16): "Victory Day",
}

# Major festival dates (Pohela Boishakh, approximate Durga Puja Ashtami-Dashami)
BD_FESTIVALS: dict[tuple[int, int], str] = {
    (4, 14): "Pohela Boishakh",
    (10, 19): "Durga Puja Peak",
    (10, 20): "Durga Puja Peak",
    (10, 21): "Durga Puja Peak",
}


@dataclass
class FactorItem:
    key: str
    label: str
    delta: float


def _in_box(lat: float, lng: float, box: tuple[float, float, float, float]) -> bool:
    return box[0] <= lat <= box[1] and box[2] <= lng <= box[3]


def _in_metro(lat: float, lng: float) -> bool:
    return _in_box(lat, lng, DHAKA_METRO) or _in_box(lat, lng, CTG_METRO)


# ---------------------------------------------------------------------------
# Factor 1: Weather & Highway Visibility (Open-Meteo)
# ---------------------------------------------------------------------------


def classify_weather(current: dict) -> tuple[float, str]:
    """Map Open-Meteo current weather fields to Bangladesh highway weather delta."""
    wmo = int(current.get("weather_code") or 0)
    precip = float(current.get("precipitation") or 0.0)
    wind = float(current.get("wind_speed_10m") or 0.0)
    vis = current.get("visibility")
    vis_m = float(vis) if vis is not None else 10_000.0

    candidates: list[tuple[float, str]] = [(0.0, "Clear")]
    if 95 <= wmo <= 99 or wind > 50.0:
        candidates.append((0.28, "Storm / Kalboishakhi"))
    if vis_m < 150.0:
        candidates.append((0.25, "Dense Highway Fog"))
    elif vis_m < 500.0:
        candidates.append((0.18, "Winter Highway Fog"))
    if precip > 15.0:
        candidates.append((0.22, "Extreme Rain / Waterlogging"))
    elif precip >= 4.0:
        candidates.append((0.14, "Heavy Monsoon Rain"))
    elif precip >= 0.5:
        candidates.append((0.06, "Light Rain / Drizzle"))
    return max(candidates, key=lambda x: x[0])


async def fetch_open_meteo(lat: float, lng: float) -> dict | None:
    """Fetch current weather from Open-Meteo with 15-min 0.1-deg grid cache."""
    settings = get_settings()
    if not settings.weather_enabled:
        return None
    key = (round(lat, 1), round(lng, 1))
    now_m = time.monotonic()
    cached = _WEATHER_CACHE.get(key)
    if cached and cached[0] > now_m:
        return cached[1]

    url = (
        "https://api.open-meteo.com/v1/forecast"
        f"?latitude={key[0]}&longitude={key[1]}"
        "&current=weather_code,precipitation,wind_speed_10m,visibility"
    )
    try:
        async with httpx.AsyncClient(timeout=settings.weather_timeout) as client:
            resp = await client.get(url)
            if resp.status_code == 200:
                current = resp.json().get("current") or {}
                _WEATHER_CACHE[key] = (now_m + WEATHER_CACHE_TTL, current)
                return current
    except Exception:
        pass
    return None


async def weather_factor(
    pickup: tuple[float, float],
    dropoff: tuple[float, float],
) -> FactorItem:
    """Evaluate Open-Meteo at pickup, midpoint, and drop-off; take the maximum active hazard."""
    mid = ((pickup[0] + dropoff[0]) / 2.0, (pickup[1] + dropoff[1]) / 2.0)
    best_delta, best_label = 0.0, "Clear"
    for pt in (pickup, mid, dropoff):
        current = await fetch_open_meteo(pt[0], pt[1])
        if current:
            d, lbl = classify_weather(current)
            if d > best_delta:
                best_delta, best_label = d, lbl
    return FactorItem("weather", best_label, round(best_delta, 4))


# ---------------------------------------------------------------------------
# Factor 2: Real-Time Traffic & Highway Congestion
# ---------------------------------------------------------------------------


def traffic_factor(route_min: float, free_flow_min: float) -> FactorItem:
    rho = route_min / max(free_flow_min, 1.0)
    if rho <= 1.15:
        return FactorItem("traffic", "Normal Highway Flow", 0.0)
    if rho <= 1.40:
        t = (rho - 1.15) / (1.40 - 1.15)
        delta = 0.05 + t * (0.12 - 0.05)
        return FactorItem("traffic", f"Moderate Congestion ({rho:.2f}x)", round(delta, 4))
    if rho <= 1.80:
        t = (rho - 1.40) / (1.80 - 1.40)
        delta = 0.12 + t * (0.22 - 0.12)
        return FactorItem("traffic", f"Heavy Highway Jam ({rho:.2f}x)", round(delta, 4))
    return FactorItem("traffic", f"Severe Gridlock ({rho:.2f}x)", 0.25)


# ---------------------------------------------------------------------------
# Factor 3: Bangladesh Festivals, Holidays & Directional Weekend Rush
# ---------------------------------------------------------------------------


def event_factor(
    pickup: tuple[float, float],
    dropoff: tuple[float, float],
    dt_utc: datetime,
    custom_eid_dates: list[date] | None = None,
) -> tuple[FactorItem, bool]:
    """Return (FactorItem, is_eid_peak) using BST calendar & Dhaka/Ctg directional rules."""
    dt_bst = dt_utc.astimezone(BST)
    d = dt_bst.date()
    in_pick = _in_metro(*pickup)
    in_drop = _in_metro(*dropoff)
    outbound = in_pick and not in_drop
    inbound = in_drop and not in_pick

    eid_dates = list(DEFAULT_EID_DATES) + list(custom_eid_dates or [])
    for eid in eid_dates:
        diff = (d - eid).days
        if -4 <= diff <= -1:
            if outbound:
                return FactorItem("event", "Pre-Eid Outbound Peak", 0.55), True
            if inbound:
                return FactorItem("event", "Pre-Eid Backhaul Discount", -0.10), False
            return FactorItem("event", "Pre-Eid Peak", 0.35), True
        if 2 <= diff <= 6:
            if inbound:
                return FactorItem("event", "Post-Eid Return Rush", 0.50), True
            if outbound:
                return FactorItem("event", "Post-Eid Backhaul Discount", -0.10), False
            return FactorItem("event", "Post-Eid Travel Rush", 0.30), True

    md = (d.month, d.day)
    if md in BD_FESTIVALS:
        return FactorItem("event", BD_FESTIVALS[md], 0.22), False
    if md in BD_PUBLIC_HOLIDAYS:
        return FactorItem("event", f"Public Holiday ({BD_PUBLIC_HOLIDAYS[md]})", 0.15), False

    # Weekend rush: Thu 16:00-23:59 outbound (weekday=3), Sat 14:00-22:00 inbound (weekday=5)
    wd = dt_bst.weekday()
    hr = dt_bst.hour
    if wd == 3 and hr >= 16 and outbound:
        return FactorItem("event", "Thursday Outbound Rush", 0.10), False
    if wd == 5 and 14 <= hr <= 22 and inbound:
        return FactorItem("event", "Saturday Inbound Rush", 0.10), False

    return FactorItem("event", "Normal Day", 0.0), False


# ---------------------------------------------------------------------------
# Factor 4: Time-of-Day & Night Highway Risk
# ---------------------------------------------------------------------------


def time_of_day_factor(dt_utc: datetime) -> FactorItem:
    hr = dt_utc.astimezone(BST).hour
    if hr >= 22 or hr < 5:
        return FactorItem("time", "Late Night Highway (22:00-05:00 BST)", 0.15)
    if 5 <= hr < 7:
        return FactorItem("time", "Early Morning Departure", 0.05)
    return FactorItem("time", "Daytime", 0.0)


# ---------------------------------------------------------------------------
# Factor 5: Live Corridor Supply-Demand Ratio
# ---------------------------------------------------------------------------


def supply_demand_factor(open_requests: int, available_drivers: int) -> FactorItem:
    r_sd = (max(0, open_requests) + 1.0) / (max(0, available_drivers) + 1.0)
    if r_sd < 0.5:
        return FactorItem("demand", "High Driver Supply Discount", -0.05)
    if r_sd <= 1.2:
        return FactorItem("demand", "Balanced Supply & Demand", 0.0)
    if r_sd <= 2.5:
        t = (r_sd - 1.2) / (2.5 - 1.2)
        delta = 0.05 + t * (0.15 - 0.05)
        return FactorItem("demand", "Busy Corridor Demand", round(delta, 4))
    return FactorItem("demand", "Driver Shortage", 0.20)


# ---------------------------------------------------------------------------
# Factor 6: Empty-Return / Deadhead Risk
# ---------------------------------------------------------------------------


def empty_return_factor(drop_lat: float, drop_lng: float, trip_mode: str = "shared") -> FactorItem:
    if trip_mode in ("rental", "round_trip"):
        return FactorItem("return", "Round-Trip / Rental", 0.0)
    for name, hlat, hlng, rad in TIER1_HUBS:
        if geo.haversine_km(drop_lat, drop_lng, hlat, hlng) <= rad:
            return FactorItem("return", f"Tier-1 Hub ({name})", 0.0)
    for name, hlat, hlng, rad in TIER2_DISTRICTS:
        if geo.haversine_km(drop_lat, drop_lng, hlat, hlng) <= rad:
            return FactorItem("return", f"District Drop-off ({name})", 0.06)
    return FactorItem("return", "Remote Upazila / Rural Drop-off", 0.14)


# ---------------------------------------------------------------------------
# Factor 7: Admin Emergency / Corridor Override Reader
# ---------------------------------------------------------------------------


async def admin_override_factor(
    db: AsyncSession | None,
    dt_utc: datetime,
    pickup_name: str | None = None,
    drop_name: str | None = None,
) -> tuple[FactorItem, list[date]]:
    """Read active PricingOverride rows from DB; returns (admin_factor, custom_eid_dates)."""
    if db is None:
        return FactorItem("admin", "No Override", 0.0), []

    rows = (await db.scalars(select(PricingOverride).where(PricingOverride.is_active.is_(True)))).all()
    total_delta = 0.0
    labels: list[str] = []
    custom_eids: list[date] = []

    p_low = (pickup_name or "").lower()
    d_low = (drop_name or "").lower()

    for ov in rows:
        starts = ov.starts_at
        ends = ov.ends_at
        if starts is not None:
            s_aware = starts if starts.tzinfo else starts.replace(tzinfo=timezone.utc)
            if dt_utc < s_aware:
                if ov.scope == "eid_date":
                    custom_eids.append(s_aware.astimezone(BST).date())
                continue
        if ends is not None:
            e_aware = ends if ends.tzinfo else ends.replace(tzinfo=timezone.utc)
            if dt_utc > e_aware:
                continue

        if ov.scope == "eid_date" and starts is not None:
            s_aware = starts if starts.tzinfo else starts.replace(tzinfo=timezone.utc)
            custom_eids.append(s_aware.astimezone(BST).date())
            continue

        if ov.scope == "nationwide":
            total_delta += ov.delta
            labels.append(ov.name)
        elif ov.scope == "corridor":
            orig_ok = not ov.corridor_origin or ov.corridor_origin.lower() in p_low
            dest_ok = not ov.corridor_dest or ov.corridor_dest.lower() in d_low
            if orig_ok and dest_ok:
                total_delta += ov.delta
                labels.append(ov.name)

    clamped = max(-0.20, min(0.50, total_delta))
    label = ", ".join(labels) if labels else "No Override"
    return FactorItem("admin", label, round(clamped, 4)), custom_eids
