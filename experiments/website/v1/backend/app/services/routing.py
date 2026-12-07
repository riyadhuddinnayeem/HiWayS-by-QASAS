"""OSRM routing client with Haversine x 1.25 fallback, Bangladesh bridge toll advisory, and 1D polyline snapping."""

from __future__ import annotations

from dataclasses import dataclass

import httpx

from ..config import get_settings
from . import geo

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
