"""Small geography helpers. Pure Python so they work on PostgreSQL and SQLite alike.

Straight-line distances are multiplied by ROAD_FACTOR to approximate road distance
until a routing service is plugged in. Clients may send their own routed distance.
"""

from __future__ import annotations

import math

EARTH_RADIUS_KM = 6371.0088
ROAD_FACTOR = 1.25  # typical road distance / straight-line distance for Bangladesh highways


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * EARTH_RADIUS_KM * math.asin(min(1.0, math.sqrt(a)))


def road_distance_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    return haversine_km(lat1, lng1, lat2, lng2) * ROAD_FACTOR


def _to_km(lat: float, lng: float, ref_lat: float) -> tuple[float, float]:
    """Local flat projection in km (accurate enough over a few hundred km)."""
    x = math.radians(lng) * EARTH_RADIUS_KM * math.cos(math.radians(ref_lat))
    y = math.radians(lat) * EARTH_RADIUS_KM
    return x, y


def point_to_segment(plat: float, plng: float, alat: float, alng: float, blat: float, blng: float) -> tuple[float, float]:
    """Distance (km) from a point to the segment A-B, and the position t in [0, 1] of its projection along A-B."""
    ref = (alat + blat) / 2
    px, py = _to_km(plat, plng, ref)
    ax, ay = _to_km(alat, alng, ref)
    bx, by = _to_km(blat, blng, ref)
    dx, dy = bx - ax, by - ay
    length2 = dx * dx + dy * dy
    if length2 == 0:
        return math.hypot(px - ax, py - ay), 0.0
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length2))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy)), t


def polyline_position(points: list[tuple[float, float]], lat: float, lng: float) -> tuple[float, float]:
    """Distance (km) from a point to a route polyline, and how far along the route its projection lies (0 to 1)."""
    lengths = [haversine_km(*a, *b) for a, b in zip(points, points[1:])]
    total = sum(lengths) or 1.0
    best_d, best_progress, walked = float("inf"), 0.0, 0.0
    for (a, b), seg in zip(zip(points, points[1:]), lengths):
        d, t = point_to_segment(lat, lng, *a, *b)
        if d < best_d:
            best_d, best_progress = d, (walked + t * seg) / total
        walked += seg
    return best_d, best_progress


def corridor_matches(
    route: list[tuple[float, float]],
    width_km: float,
    pickup: tuple[float, float],
    drop: tuple[float, float],
) -> bool:
    """A request fits a corridor when pickup and drop-off are both within ``width_km`` of the route
    (origin, optional waypoints, destination) and the rider travels in the corridor's direction:
    the pickup comes before the drop-off along the route."""
    d_pick, p_pick = polyline_position(route, *pickup)
    d_drop, p_drop = polyline_position(route, *drop)
    return d_pick <= width_km and d_drop <= width_km and p_pick + 0.02 <= p_drop


# Official bounding box covering all 64 districts of Bangladesh (including Saint Martin's Island to Tetulia).
BD_LAT = (20.34, 26.75)
BD_LNG = (88.0, 92.75)
BD_BOUNDS = [[BD_LAT[0], BD_LNG[0]], [BD_LAT[1], BD_LNG[1]]]


def roughly_in_bangladesh(lat: float, lng: float) -> bool:
    return BD_LAT[0] <= lat <= BD_LAT[1] and BD_LNG[0] <= lng <= BD_LNG[1]


def assert_in_bangladesh(lat: float, lng: float, label: str = "Location") -> None:
    if not roughly_in_bangladesh(lat, lng):
        raise ValueError(f"{label} must be within Bangladesh (lat {BD_LAT[0]}..{BD_LAT[1]}, lng {BD_LNG[0]}..{BD_LNG[1]})")
