"""HiWayS fare engine.

Model (all amounts in BDT):

* Every vehicle category has a rate card taken from the HiWayS summary rate card:
  all-inclusive fare per km (min-max), fuel cost per km (min-max) and typical daily
  body rent (min-max).
* The **per-km rate depends on trip length.** Short trips cost more per km
  (the driver still pays the same pickup/idle overhead), long highway trips cost
  less. We interpolate on a log scale between the category's *max* rate at
  ``SHORT_TRIP_KM`` and its *min* rate at ``LONG_TRIP_KM``.
* **Time is charged only for delay.** The per-km rate already pays for travel at
  the free-flow speed (``REF_SPEED_KMH``). If the trip takes longer than the free-flow
  time (traffic, a jam, a waiting stop), every extra minute is charged at the
  per-minute rate. Passengers are not charged for time the driver caused.
* The per-minute rate is ``TIME_FACTOR`` of the value of a minute of free-flow
  travel, so it follows the vehicle class automatically.
* A **driver cost floor** (fuel + body rent spread over ``REF_DAILY_KM``) is
  calculated with the same interpolation. Bids below the floor are never
  suggested, so the driver is never asked to lose money.
* Shared rides split each route segment equally between the passengers on board
  for that segment (see :func:`split_fares`).
"""

from __future__ import annotations

import math
from dataclasses import dataclass

SHORT_TRIP_KM = 30.0
LONG_TRIP_KM = 300.0
REF_SPEED_KMH = 50.0  # free-flow intercity average
TIME_FACTOR = 0.12  # per-minute rate = 12% of a free-flow minute's fare
REF_DAILY_KM = 400.0  # km a vehicle typically covers per rented day
MINIMUM_FARE_KM = 5.0  # minimum fare = 5 km at the short-trip rate
BID_LOW_FACTOR = 0.85  # lowest suggested bid = 85% of the estimate (not below floor)
BID_HIGH_FACTOR = 1.25
ROUND_TO = 5  # round fares to the nearest 5 BDT


@dataclass(frozen=True)
class RateCard:
    key: str
    label: str
    examples: str
    seats_min: int
    seats_max: int
    fuel_min: float
    fuel_max: float
    fare_min: float
    fare_max: float
    rent_min: float
    rent_max: float

    @property
    def fare_mid(self) -> float:
        return (self.fare_min + self.fare_max) / 2

    @property
    def rent_mid(self) -> float:
        return (self.rent_min + self.rent_max) / 2


RATE_CARDS: dict[str, RateCard] = {
    c.key: c
    for c in [
        RateCard("sedan", "Sedan", "Axio / Premio", 4, 4, 10, 25, 25, 50, 3000, 4500),
        RateCard("mpv", "Executive MPV", "New Noah / Voxy", 6, 7, 12, 22, 35, 65, 5000, 6000),
        RateCard("microbus", "Standard Microbus", "Noah / HiAce", 8, 11, 12, 28, 40, 70, 4000, 5500),
        RateCard("grand_cabin", "Grand Cabin / High-Roof Micro", "Grand Cabin", 12, 15, 20, 40, 55, 90, 6000, 9000),
        RateCard("suv", "Luxury SUV", "Prado / Fortuner", 7, 7, 25, 40, 80, 150, 12000, 22000),
        RateCard("coaster", "Tourist Minibus", "Coaster", 22, 29, 35, 50, 80, 130, 10000, 16000),
    ]
}


def get_card(category: str) -> RateCard:
    try:
        return RATE_CARDS[category]
    except KeyError:
        raise ValueError(f"Unknown vehicle category: {category}") from None


def _round(amount: float) -> int:
    return int(round(amount / ROUND_TO) * ROUND_TO)


def length_weight(distance_km: float) -> float:
    """0.0 for a short trip (<= SHORT_TRIP_KM) up to 1.0 for a long trip (>= LONG_TRIP_KM)."""
    if distance_km <= SHORT_TRIP_KM:
        return 0.0
    if distance_km >= LONG_TRIP_KM:
        return 1.0
    return (math.log(distance_km) - math.log(SHORT_TRIP_KM)) / (math.log(LONG_TRIP_KM) - math.log(SHORT_TRIP_KM))


def _lerp_down(high: float, low: float, t: float) -> float:
    return high - (high - low) * t


def per_km_rate(card: RateCard, distance_km: float) -> float:
    return _lerp_down(card.fare_max, card.fare_min, length_weight(distance_km))


def per_minute_rate(card: RateCard) -> float:
    return TIME_FACTOR * card.fare_mid * REF_SPEED_KMH / 60.0


def free_flow_minutes(distance_km: float) -> float:
    return distance_km / REF_SPEED_KMH * 60.0


def driver_cost_per_km(card: RateCard, distance_km: float) -> float:
    fuel = _lerp_down(card.fuel_max, card.fuel_min, length_weight(distance_km))
    return fuel + card.rent_mid / REF_DAILY_KM


def estimate_fare(category: str, distance_km: float, duration_min: float | None = None) -> dict:
    """Fare for one vehicle trip of ``distance_km`` that takes ``duration_min`` minutes."""
    if distance_km <= 0:
        raise ValueError("distance_km must be greater than zero")
    card = get_card(category)

    per_km = per_km_rate(card, distance_km)
    per_min = per_minute_rate(card)
    free_flow = free_flow_minutes(distance_km)
    duration = free_flow if duration_min is None else max(duration_min, 0.0)
    delay = max(0.0, duration - free_flow)

    distance_charge = per_km * distance_km
    time_charge = per_min * delay
    minimum_fare = per_km_rate(card, 0) * MINIMUM_FARE_KM
    total = _round(max(distance_charge + time_charge, minimum_fare))

    floor = _round(driver_cost_per_km(card, distance_km) * distance_km)
    bid_min = max(floor, _round(total * BID_LOW_FACTOR))
    bid_max = _round(total * BID_HIGH_FACTOR)

    return {
        "category": card.key,
        "label": card.label,
        "distance_km": round(distance_km, 2),
        "duration_min": round(duration, 1),
        "free_flow_min": round(free_flow, 1),
        "delay_min": round(delay, 1),
        "per_km": round(per_km, 2),
        "per_minute": round(per_min, 2),
        "distance_charge": _round(distance_charge),
        "time_charge": _round(time_charge),
        "minimum_fare": _round(minimum_fare),
        "total": total,
        "driver_floor": floor,
        "bid_min": bid_min,
        "bid_max": bid_max,
        "seats_min": card.seats_min,
        "seats_max": card.seats_max,
    }


def overshoot_fare(category: str, contracted_km: float, extra_km: float, extra_min: float) -> dict:
    """Extra charge when a passenger stays aboard past their drop-off point.

    The rate follows the *whole* distance the passenger has now travelled, and
    time is charged only for delay beyond free-flow, exactly like a normal trip.
    """
    if extra_km < 0 or extra_min < 0:
        raise ValueError("extra_km and extra_min cannot be negative")
    card = get_card(category)
    per_km = per_km_rate(card, contracted_km + extra_km)
    delay = max(0.0, extra_min - free_flow_minutes(extra_km))
    distance_charge = per_km * extra_km
    time_charge = per_minute_rate(card) * delay
    return {
        "per_km": round(per_km, 2),
        "distance_charge": _round(distance_charge),
        "time_charge": _round(time_charge),
        "total": _round(distance_charge + time_charge),
    }


def split_fares(
    segments_km: list[float],
    passengers: list[dict],
    category: str,
    segment_delay_min: list[float] | None = None,
) -> dict:
    """Split a shared ride between passengers.

    ``segments_km[i]`` is the distance between stop *i* and stop *i + 1*.
    Each passenger is ``{"id": ..., "board": stop_index, "alight": stop_index}`` and
    is on board for segments ``board .. alight - 1``.

    The vehicle's per-km rate is fixed from the *whole route* distance so it never
    changes when someone gets off. Each segment's cost is divided equally among
    the passengers on board for that segment only.
    """
    if not segments_km or any(s <= 0 for s in segments_km):
        raise ValueError("segments_km must be a non-empty list of positive distances")
    n_stops = len(segments_km) + 1
    for p in passengers:
        if not (0 <= p["board"] < p["alight"] < n_stops):
            raise ValueError(f"Passenger {p['id']} has an invalid board/alight stop")
    delays = segment_delay_min or [0.0] * len(segments_km)
    if len(delays) != len(segments_km):
        raise ValueError("segment_delay_min must match segments_km")

    card = get_card(category)
    per_km = per_km_rate(card, sum(segments_km))
    per_min = per_minute_rate(card)

    shares = {p["id"]: 0.0 for p in passengers}
    segment_rows = []
    for i, km in enumerate(segments_km):
        on_board = [p["id"] for p in passengers if p["board"] <= i < p["alight"]]
        cost = per_km * km + per_min * max(0.0, delays[i])
        if on_board:
            each = cost / len(on_board)
            for pid in on_board:
                shares[pid] += each
        segment_rows.append(
            {"segment": i, "km": km, "cost": round(cost, 2), "passengers": on_board, "each": round(cost / len(on_board), 2) if on_board else 0.0}
        )

    return {
        "per_km": round(per_km, 2),
        "segments": segment_rows,
        "passenger_totals": {pid: _round(amount) for pid, amount in shares.items()},
        "uncovered_cost": round(sum(r["cost"] for r in segment_rows if not r["passengers"]), 2),
    }


# ---------------------------------------------------------------------------
# v2.0 — 7-Factor Bangladesh Dynamic Pricing Model (BD-DPM) & Rent-a-Car Quote
# ---------------------------------------------------------------------------

SURGE_CAP_NORMAL = 1.75
SURGE_CAP_EID = 2.25
MULTIPLIER_FLOOR = 0.85


async def estimate_dynamic_fare(
    category: str,
    pickup: tuple[float, float],
    dropoff: tuple[float, float],
    *,
    distance_km: float | None = None,
    duration_min: float | None = None,
    pickup_time: object | None = None,
    trip_mode: str = "shared",
    pickup_name: str | None = None,
    drop_name: str | None = None,
    open_requests: int = 0,
    available_drivers: int = 0,
    db=None,
    weather_override: float | None = None,
) -> dict:
    """Compute the 7-Factor BD-DPM dynamic fare, hard-capped multiplier, bidding guardrails, and breakdown."""
    from datetime import datetime, timezone

    from . import pricing_signals as sig
    from . import routing

    card = get_card(category)
    dt_utc = pickup_time if isinstance(pickup_time, datetime) else datetime.now(timezone.utc)
    if dt_utc.tzinfo is None:
        dt_utc = dt_utc.replace(tzinfo=timezone.utc)

    # Routing (OSRM with Haversine x 1.25 fallback)
    route = await routing.route_trip(pickup[0], pickup[1], dropoff[0], dropoff[1])
    dist_km = distance_km if (distance_km is not None and distance_km > 0) else route.distance_km
    dur_min = duration_min if (duration_min is not None and duration_min >= 0) else route.duration_min

    # Base distance & delay fare
    per_km = per_km_rate(card, dist_km)
    per_min = per_minute_rate(card)
    free_flow = free_flow_minutes(dist_km)
    delay = max(0.0, dur_min - free_flow)
    minimum_fare = per_km_rate(card, 0) * MINIMUM_FARE_KM
    f_base_raw = max(per_km * dist_km + per_min * delay, minimum_fare)
    f_base = _round(f_base_raw)
    c_floor_raw = driver_cost_per_km(card, dist_km) * dist_km

    # 7 Dynamic Factors
    admin_f, custom_eids = await sig.admin_override_factor(db, dt_utc, pickup_name, drop_name)
    if weather_override is not None:
        w_f = sig.FactorItem("weather", "Weather Adjustment", round(weather_override, 4))
    else:
        w_f = await sig.weather_factor(pickup, dropoff)
    tr_f = sig.traffic_factor(dur_min, free_flow)
    ev_f, is_eid_peak = sig.event_factor(pickup, dropoff, dt_utc, custom_eid_dates=custom_eids)
    tm_f = sig.time_of_day_factor(dt_utc)
    sd_f = sig.supply_demand_factor(open_requests, available_drivers)
    rt_f = sig.empty_return_factor(dropoff[0], dropoff[1], trip_mode=trip_mode)

    all_factors = [w_f, tr_f, ev_f, tm_f, sd_f, rt_f, admin_f]
    m_raw = 1.0 + sum(f.delta for f in all_factors)
    m_cap = SURGE_CAP_EID if is_eid_peak else SURGE_CAP_NORMAL
    m_final = max(MULTIPLIER_FLOOR, min(m_cap, m_raw))
    surge_cap_applied = m_raw > m_cap

    f_suggested = _round(f_base_raw * m_final)
    floor_mult = min(1.25, 1.0 + 0.5 * max(0.0, m_final - 1.0))
    f_floor = _round(c_floor_raw * floor_mult)
    bid_min = max(f_floor, _round(BID_LOW_FACTOR * f_suggested))
    bid_max = max(bid_min, _round(BID_HIGH_FACTOR * f_suggested))

    active_factors = [{"key": f.key, "label": f.label, "delta": round(f.delta, 3)} for f in all_factors if abs(f.delta) > 1e-6]

    return {
        "category": card.key,
        "label": card.label,
        "trip_mode": trip_mode,
        "distance_km": round(dist_km, 2),
        "duration_min": round(dur_min, 1),
        "free_flow_min": round(free_flow, 1),
        "delay_min": round(delay, 1),
        "base_fare": f_base,
        "multiplier": round(m_final, 2),
        "raw_multiplier": round(m_raw, 2),
        "surge_cap": m_cap,
        "surge_cap_applied": surge_cap_applied,
        "is_eid_peak": is_eid_peak,
        "factors": active_factors,
        "suggested_fare": f_suggested,
        "driver_floor": f_floor,
        "bid_min": bid_min,
        "bid_max": bid_max,
        "estimated_shared_fare_low": _round(f_suggested * 0.55),
        "estimated_shared_fare_high": _round(f_suggested * 0.60),
        "toll_advisory": route.toll_advisory,
        "route_source": route.source,
        "route_polyline": route.polyline,
        "seats_min": card.seats_min,
        "seats_max": card.seats_max,
    }


def estimate_rental_quote(
    category: str,
    days: int = 1,
    estimated_distance_km: float = 0.0,
    multiplier: float = 1.0,
    include_fuel: bool = False,
) -> dict:
    """Fixed upfront Rent-a-Car quote with standard Bangladesh daily km/hour/night-halt terms."""
    if days < 1 or days > 30:
        raise ValueError("days must be between 1 and 30")
    card = get_card(category)
    capped_mult = max(MULTIPLIER_FLOOR, min(1.50, multiplier))
    body_rent = card.rent_mid * days
    est_fuel = (card.fuel_max * estimated_distance_km) if (include_fuel and estimated_distance_km > 0) else 0.0
    quoted_fare = _round((body_rent + est_fuel) * capped_mult)
    extra_km_rate = _round(card.fuel_max * 1.25)
    overtime_rate = 300 if card.key in ("sedan", "mpv", "microbus") else 400
    night_halt = 600 if days > 1 else 0
    return {
        "category": card.key,
        "label": card.label,
        "days": days,
        "quoted_fare": quoted_fare,
        "body_rent_total": _round(body_rent),
        "estimated_fuel": _round(est_fuel),
        "fuel_included": include_fuel,
        "multiplier_applied": round(capped_mult, 2),
        "included_km_per_day": 200,
        "included_hours_per_day": 10,
        "extra_km_rate": extra_km_rate,
        "overtime_hour_rate": overtime_rate,
        "night_halt_allowance": night_halt,
        "terms_summary": (
            f"Includes 10 hrs & 200 km/day. Extra km: BDT {extra_km_rate}/km. "
            f"Overtime: BDT {overtime_rate}/hr. Multi-day night halt: BDT 600/night."
        ),
    }
