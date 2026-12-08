"""OSRM multi-route client for Bangladesh with realistic ETA calibration, toll advisory, and 1D polyline snapping."""

from __future__ import annotations

from dataclasses import asdict, dataclass
from datetime import datetime, timedelta, timezone

import httpx

from ..config import get_settings
from . import geo, pricing_signals

BST = timezone(timedelta(hours=6))

# Major Bangladesh highway bridges / tunnels / expressways (for informational all-inclusive toll advisory)
BD_TOLL_CROSSINGS: list[tuple[str, float, float, float]] = [
    ("Padma Bridge", 23.4455, 90.2620, 18.0),
    ("Jamuna Bridge", 24.3990, 89.7760, 18.0),
    ("Meghna-Gumti Bridge", 23.5950, 90.6140, 15.0),
    ("Karnaphuli Tunnel", 22.2380, 91.8150, 10.0),
    ("Dhaka-Mawa Expressway", 23.5500, 90.3000, 12.0),
]


@dataclass
class RouteResult:
    distance_km: float
    duration_min: float
    polyline: list[list[float]]  # [[lat, lng], ...]
    source: str  # "osrm" | "fallback"
    toll_advisory: str | None


@dataclass
class RouteAlternative:
    index: int
    label: str
    summary: str
    distance_km: float
    duration_min: float
    base_duration_min: float
    eta_multiplier: float
    polyline: list[list[float]]  # [[lat, lng], ...]
    source: str  # "osrm" | "fallback"
    toll_advisory: str | None
    is_fastest: bool = False

    def to_dict(self) -> dict:
        return asdict(self)


async def compute_bd_eta_multiplier(
    pickup: tuple[float, float],
    dropoff: tuple[float, float],
    pickup_time: datetime | None = None,
) -> float:
    """Calibrate raw OSRM travel time for Bangladesh peak hours, metro congestion, and live weather."""
    now_bst = (pickup_time or datetime.now(timezone.utc)).astimezone(BST)
    hour = now_bst.hour
    mult = 1.0

    # Dhaka / Chattogram metro peak-hour congestion (8-11 AM, 5-9 PM BST)
    touches_metro = pricing_signals._in_metro(*pickup) or pricing_signals._in_metro(*dropoff)
    if touches_metro and ((8 <= hour < 11) or (17 <= hour < 21)):
        mult += 0.22
    elif (8 <= hour < 11) or (17 <= hour < 21):
        mult += 0.10
    elif 22 <= hour or hour < 5:
        # Late-night highway travel is slightly faster
        mult -= 0.05

    # Live weather slowdown (heavy rain / fog on Bangladesh highways)
    settings = get_settings()
    if settings.weather_enabled:
        try:
            mid_lat = (pickup[0] + dropoff[0]) / 2.0
            mid_lng = (pickup[1] + dropoff[1]) / 2.0
            w = await pricing_signals.fetch_weather(mid_lat, mid_lng)
            if w:
                rain = float(w.get("rain_mm") or 0.0)
                vis = float(w.get("visibility_m") or 10000.0)
                if rain >= 5.0 or vis < 1000.0:
                    mult += 0.20
                elif rain >= 1.0 or vis < 3000.0:
                    mult += 0.10
        except Exception:
            pass

    return round(max(0.85, min(mult, 1.65)), 2)


def _route_summary(osrm_route: dict, toll_advisory: str | None, idx: int) -> str:
    legs = osrm_route.get("legs") or []
    parts: list[str] = []
    for leg in legs:
        s = (leg.get("summary") or "").strip()
        if s and s not in parts:
            parts.append(s)
    if parts:
        return " · ".join(parts[:2])
    if toll_advisory:
        return toll_advisory.replace("Route crosses ", "via ").replace(" (all-inclusive in bid)", "")
    return "Main highway" if idx == 0 else f"Alternative route {idx}"


async def route_alternatives(
    pickup_lat: float,
    pickup_lng: float,
    drop_lat: float,
    drop_lng: float,
    *,
    waypoints: list[tuple[float, float]] | None = None,
    max_alternatives: int = 3,
    pickup_time: datetime | None = None,
) -> list[RouteAlternative]:
    """Fetch up to 3 driving routes across Bangladesh from OSRM with realistic ETA and toll advisories."""
    geo.assert_in_bangladesh(pickup_lat, pickup_lng, "Pickup location")
    geo.assert_in_bangladesh(drop_lat, drop_lng, "Drop-off location")
    clean_waypoints: list[tuple[float, float]] = []
    for i, wp in enumerate(waypoints or []):
        geo.assert_in_bangladesh(wp[0], wp[1], f"Waypoint {i + 1}")
        clean_waypoints.append((float(wp[0]), float(wp[1])))

    settings = get_settings()
    eta_mult = await compute_bd_eta_multiplier((pickup_lat, pickup_lng), (drop_lat, drop_lng), pickup_time=pickup_time)

    all_pts = [(pickup_lat, pickup_lng), *clean_waypoints, (drop_lat, drop_lng)]
    fallback_km = max(
        0.5,
        sum(geo.road_distance_km(a[0], a[1], b[0], b[1]) for a, b in zip(all_pts, all_pts[1:])),
    )
    fallback_base_min = max(1.0, (fallback_km / 45.0) * 60.0)
    fallback_poly = [[float(p[0]), float(p[1])] for p in all_pts]

    alt_count = max(1, min(int(max_alternatives), 3))
    if settings.osrm_enabled and settings.osrm_url:
        coord_str = ";".join(f"{p[1]},{p[0]}" for p in all_pts)
        # OSRM only supports alternatives=true/N when there are 2 coordinates (no intermediate via waypoints)
        alt_param = f"alternatives={alt_count}" if not clean_waypoints and alt_count > 1 else "alternatives=false"
        url = (
            f"{settings.osrm_url.rstrip('/')}/route/v1/driving/{coord_str}"
            f"?{alt_param}&overview=full&geometries=geojson&steps=false"
        )
        try:
            async with httpx.AsyncClient(timeout=settings.osrm_timeout) as client:
                resp = await client.get(url)
                if resp.status_code == 200:
                    data = resp.json()
                    raw_routes = (data.get("routes") or [])[:alt_count]
                    if raw_routes:
                        parsed: list[RouteAlternative] = []
                        for idx, r in enumerate(raw_routes):
                            dist_km = max(0.5, float(r["distance"]) / 1000.0)
                            base_min = max(1.0, float(r["duration"]) / 60.0)
                            adj_min = max(1.0, base_min * eta_mult)
                            coords = (r.get("geometry") or {}).get("coordinates") or []
                            poly = [[float(c[1]), float(c[0])] for c in coords] if len(coords) >= 2 else fallback_poly
                            advisory = detect_toll_advisory((pickup_lat, pickup_lng), (drop_lat, drop_lng), poly)
                            parsed.append(
                                RouteAlternative(
                                    index=idx,
                                    label="Fastest route" if idx == 0 else f"Alternative {idx}",
                                    summary=_route_summary(r, advisory, idx),
                                    distance_km=round(dist_km, 2),
                                    duration_min=round(adj_min, 1),
                                    base_duration_min=round(base_min, 1),
                                    eta_multiplier=eta_mult,
                                    polyline=poly,
                                    source="osrm",
                                    toll_advisory=advisory,
                                    is_fastest=False,
                                )
                            )
                        parsed.sort(key=lambda item: (item.duration_min, item.distance_km))
                        for i, item in enumerate(parsed):
                            item.index = i
                            item.is_fastest = i == 0
                            item.label = "Fastest route" if i == 0 else f"Alternative {i}"
                        return parsed
        except Exception:
            pass

    advisory = detect_toll_advisory((pickup_lat, pickup_lng), (drop_lat, drop_lng), fallback_poly)
    return [
        RouteAlternative(
            index=0,
            label="Estimated route",
            summary="Direct estimate (OSRM offline)",
            distance_km=round(fallback_km, 2),
            duration_min=round(fallback_base_min * eta_mult, 1),
            base_duration_min=round(fallback_base_min, 1),
            eta_multiplier=eta_mult,
            polyline=fallback_poly,
            source="fallback",
            toll_advisory=advisory,
            is_fastest=True,
        )
    ]


def detect_toll_advisory(
    pickup: tuple[float, float],
    dropoff: tuple[float, float],
    polyline: list[list[float]] | None = None,
) -> str | None:
    """Detect if the route passes near a major Bangladesh tolled bridge/tunnel/expressway."""
    pts: list[tuple[float, float]] = (
        [(float(p[0]), float(p[1])) for p in polyline]
        if polyline and len(polyline) >= 2
        else [pickup, dropoff]
    )
    # Only flag crossings for trips > 15 km so intra-city hops near a bridge aren't mislabelled
    if geo.haversine_km(*pickup, *dropoff) < 15.0:
        return None
    crossed: list[str] = []
    for name, clat, clng, radius_km in BD_TOLL_CROSSINGS:
        dist_km, progress = geo.polyline_position(pts, clat, clng)
        if dist_km <= radius_km and 0.05 <= progress <= 0.95:
            crossed.append(name)
    if not crossed:
        return None
    joined = ", ".join(crossed)
    return f"Route crosses {joined} (all-inclusive in bid)"


async def route_trip(
    pickup_lat: float,
    pickup_lng: float,
    drop_lat: float,
    drop_lng: float,
) -> RouteResult:
    """Fetch driving distance, duration, and polyline from OSRM; fall back to Haversine x 1.25."""
    settings = get_settings()
    fallback_km = max(0.5, geo.road_distance_km(pickup_lat, pickup_lng, drop_lat, drop_lng))
    fallback_min = (fallback_km / 50.0) * 60.0
    fallback_poly = [[pickup_lat, pickup_lng], [drop_lat, drop_lng]]

    if settings.osrm_enabled and settings.osrm_url:
        url = (
            f"{settings.osrm_url.rstrip('/')}/route/v1/driving/"
            f"{pickup_lng},{pickup_lat};{drop_lng},{drop_lat}"
            "?overview=full&geometries=geojson"
        )
        try:
            async with httpx.AsyncClient(timeout=settings.osrm_timeout) as client:
                resp = await client.get(url)
                if resp.status_code == 200:
                    data = resp.json()
                    routes = data.get("routes") or []
                    if routes:
                        r0 = routes[0]
                        dist_km = max(0.5, float(r0["distance"]) / 1000.0)
                        dur_min = max(1.0, float(r0["duration"]) / 60.0)
                        coords = (r0.get("geometry") or {}).get("coordinates") or []
                        # GeoJSON is [lng, lat]; convert to [lat, lng]
                        poly = [[float(c[1]), float(c[0])] for c in coords] if len(coords) >= 2 else fallback_poly
                        advisory = detect_toll_advisory((pickup_lat, pickup_lng), (drop_lat, drop_lng), poly)
                        return RouteResult(
                            distance_km=round(dist_km, 2),
                            duration_min=round(dur_min, 1),
                            polyline=poly,
                            source="osrm",
                            toll_advisory=advisory,
                        )
        except Exception:
            pass

    advisory = detect_toll_advisory((pickup_lat, pickup_lng), (drop_lat, drop_lng), fallback_poly)
    return RouteResult(
        distance_km=round(fallback_km, 2),
        duration_min=round(fallback_min, 1),
        polyline=fallback_poly,
        source="fallback",
        toll_advisory=advisory,
    )


def project_point_on_polyline(
    polyline: list[list[float]] | list[tuple[float, float]],
    lat: float,
    lng: float,
) -> tuple[float, float]:
    """1D Polyline Snapping: snap (lat, lng) to the nearest point on the route polyline.

    Returns ``(projected_km, perpendicular_distance_km)`` along the cumulative route distance.
    Immune to off-highway pickup/drop-off detours!
    """
    if not polyline or len(polyline) < 2:
        return 0.0, 0.0

    best_d = float("inf")
    best_km = 0.0
    walked_km = 0.0
    for a, b in zip(polyline, polyline[1:]):
        alat, alng = float(a[0]), float(a[1])
        blat, blng = float(b[0]), float(b[1])
        seg_km = geo.haversine_km(alat, alng, blat, blng)
        d, t = geo.point_to_segment(lat, lng, alat, alng, blat, blng)
        if d < best_d:
            best_d = d
            best_km = walked_km + t * seg_km
        walked_km += seg_km
    return round(best_km, 3), round(best_d, 3)


def polyline_total_km(polyline: list[list[float]] | list[tuple[float, float]]) -> float:
    if not polyline or len(polyline) < 2:
        return 0.0
    return sum(
        geo.haversine_km(float(a[0]), float(a[1]), float(b[0]), float(b[1]))
        for a, b in zip(polyline, polyline[1:])
    )


def project_booking_on_route(
    polyline: list[list[float]] | list[tuple[float, float]] | None,
    pickup_lat: float,
    pickup_lng: float,
    drop_lat: float,
    drop_lng: float,
    contracted_km: float,
) -> tuple[float, float]:
    """Project a booking's pickup & drop-off onto the ride's corridor polyline.

    Scales straight-line polyline projections to match road ``contracted_km`` when using a 2-point fallback polyline.
    """
    if not polyline or len(polyline) < 2:
        return 0.0, round(contracted_km, 3)

    raw_start, _ = project_point_on_polyline(polyline, pickup_lat, pickup_lng)
    raw_end, _ = project_point_on_polyline(polyline, drop_lat, drop_lng)
    if raw_end <= raw_start:
        return round(raw_start, 3), round(raw_start + contracted_km, 3)

    # If the polyline is a coarse 2-point fallback, scale by ROAD_FACTOR so projected km aligns with road km
    if len(polyline) == 2:
        return round(raw_start * geo.ROAD_FACTOR, 3), round(raw_end * geo.ROAD_FACTOR, 3)
    return round(raw_start, 3), round(raw_end, 3)
