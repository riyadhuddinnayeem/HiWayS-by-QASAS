"""Final fare settlement: legacy odometer share_ratio + v2.0 HiWayS Win-Win Segment Split (HiWayS-WWS).

Win-Win Segment Split invariants:
1. Detour-free projected stretches on the corridor polyline (off-highway pickup detours never billed to co-riders).
2. Seat-weighted splitting (k / n) on shared stretches.
3. Multi-stop driver coordination bonus: +15% for 2 bookings, +20% for 3+ bookings.
4. Blended shared rate max(u_p) prevents the low-bidder driver revenue drop paradox.
5. Passenger Cap Guarantee: no passenger ever pays more than their agreed_fare for their contracted route.
6. Overshoot is billed 100% solely to the overshooting passenger (never split).
7. Instant finality at drop-off; OSRM projected fallback when GPS drops (< 0.2 km odometer).
"""

from __future__ import annotations

from dataclasses import dataclass

from . import fare

OVERSHOOT_TOLERANCE = 1.10  # ridden distance must exceed the contract by 10%...
OVERSHOOT_RADIUS_KM = 2.0  # ...and the passenger must leave more than 2 km from their destination
MIN_RIDDEN_KM = 0.2  # below this the odometer is unusable (no GPS pings)

MULTI_STOP_BONUS = {1: 0.00, 2: 0.15}
MULTI_STOP_BONUS_3PLUS = 0.20


def bonus_for_bookings(distinct_bookings: int) -> float:
    if distinct_bookings <= 1:
        return 0.0
    return MULTI_STOP_BONUS.get(distinct_bookings, MULTI_STOP_BONUS_3PLUS)


@dataclass
class Aboard:
    """A booking's time on the vehicle, in odometer km (legacy interface)."""

    seats: int
    board_km: float | None
    alight_km: float | None = None  # None while still aboard


@dataclass
class BookingSpan:
    """A booking's detour-free projected stretch along the ride corridor."""

    booking_id: int
    seats: int
    agreed_fare: int
    contracted_km: float
    proj_start_km: float
    proj_end_km: float


def share_ratio(me: Aboard, everyone: list[Aboard], my_alight_km: float) -> float:
    """Average fraction of the vehicle's cost carried by ``me`` between boarding and ``my_alight_km``."""
    if me.board_km is None or my_alight_km - me.board_km < MIN_RIDDEN_KM:
        return 1.0
    start, end = me.board_km, my_alight_km
    points = {start, end}
    for other in everyone:
        for x in (other.board_km, other.alight_km):
            if x is not None and start < x < end:
                points.add(x)
    cuts = sorted(points)
    carried = 0.0
    for a, b in zip(cuts, cuts[1:]):
        mid = (a + b) / 2
        occupied = sum(
            o.seats
            for o in everyone
            if o.board_km is not None and o.board_km <= mid and (o.alight_km is None or o.alight_km > mid)
        )
        occupied = max(occupied, me.seats)
        carried += (b - a) * (me.seats / occupied)
    return carried / (end - start)


def final_fare(
    *,
    category: str,
    agreed_fare: int,
    contracted_km: float,
    ridden_km: float,
    minutes_aboard: float,
    distance_from_destination_km: float | None,
    ratio: float,
) -> dict:
    """Legacy settlement helper preserved for backwards compatibility."""
    overshoot = _compute_overshoot(
        category=category,
        contracted_km=contracted_km,
        ridden_km=ridden_km,
        minutes_aboard=minutes_aboard,
        distance_from_destination_km=distance_from_destination_km,
    )
    solo_price = agreed_fare + (overshoot["total"] if overshoot else 0)
    final = max(fare.ROUND_TO, fare._round(solo_price * ratio))
    return {
        "agreed_fare": agreed_fare,
        "overshoot": overshoot,
        "solo_price": solo_price,
        "share_ratio": round(ratio, 4),
        "ridden_km": round(ridden_km, 2),
        "minutes_aboard": round(minutes_aboard, 1),
        "final_fare": final,
    }


def _compute_overshoot(
    *,
    category: str,
    contracted_km: float,
    ridden_km: float,
    minutes_aboard: float,
    distance_from_destination_km: float | None,
) -> dict | None:
    if (
        distance_from_destination_km is not None
        and distance_from_destination_km > OVERSHOOT_RADIUS_KM
        and ridden_km > contracted_km * OVERSHOOT_TOLERANCE
    ):
        extra_km = ridden_km - contracted_km
        extra_min = max(0.0, minutes_aboard - fare.free_flow_minutes(contracted_km))
        return {
            "extra_km": round(extra_km, 2),
            "extra_min": round(extra_min, 1),
            **fare.overshoot_fare(category, contracted_km, extra_km, extra_min),
        }
    return None


def win_win_contract_fare(
    me: BookingSpan,
    everyone: list[BookingSpan],
) -> dict:
    """Detour-free, seat-weighted, driver-incentivized Win-Win Segment Split for one passenger."""
    start, end = me.proj_start_km, me.proj_end_km
    span_km = end - start
    if span_km < MIN_RIDDEN_KM:
        return {
            "contract_fare": me.agreed_fare,
            "raw_split": float(me.agreed_fare),
            "savings": 0,
            "effective_ratio": 1.0,
            "segments": [],
        }

    # Normalize rate to the projected span so a solo ride always sums to exactly me.agreed_fare
    my_rate = me.agreed_fare / span_km

    cuts = sorted(
        {
            start,
            end,
            *(x for o in everyone for x in (o.proj_start_km, o.proj_end_km) if start < x < end),
        }
    )

    total = 0.0
    segments: list[dict] = []
    for a, b in zip(cuts, cuts[1:]):
        seg_km = b - a
        if seg_km <= 1e-6:
            continue
        mid = (a + b) / 2.0
        aboard = [o for o in everyone if o.proj_start_km <= mid < o.proj_end_km]
        if not any(o.booking_id == me.booking_id for o in aboard):
            aboard.append(me)

        n_bookings = len(aboard)
        n_seats = sum(o.seats for o in aboard)
        beta = bonus_for_bookings(n_bookings)

        if n_bookings == 1:
            seg_cost = my_rate * seg_km
        else:
            blended_rate = max(
                o.agreed_fare / max(o.proj_end_km - o.proj_start_km, o.contracted_km, 0.1)
                for o in aboard
            )
            shared_cost = blended_rate * seg_km * (1.0 + beta) * (me.seats / n_seats)
            seg_cost = min(my_rate * seg_km, shared_cost)

        total += seg_cost
        segments.append(
            {
                "start_km": round(a, 2),
                "end_km": round(b, 2),
                "km": round(seg_km, 2),
                "bookings_aboard": n_bookings,
                "seats_aboard": n_seats,
                "bonus_pct": int(round(beta * 100)),
                "my_cost": round(seg_cost, 2),
            }
        )

    # Ironclad Passenger Cap Guarantee: never exceed agreed_fare
    capped = min(me.agreed_fare, fare._round(total))
    contract_fare = max(fare.ROUND_TO, capped)
    effective_ratio = contract_fare / max(me.agreed_fare, 1)
    return {
        "contract_fare": contract_fare,
        "raw_split": round(total, 2),
        "savings": max(0, me.agreed_fare - contract_fare),
        "effective_ratio": round(effective_ratio, 4),
        "segments": segments,
    }


def settle_booking_win_win(
    me: BookingSpan,
    everyone: list[BookingSpan],
    *,
    category: str,
    ridden_km: float,
    minutes_aboard: float,
    distance_from_destination_km: float | None,
    commission_pct: float = 10.0,
) -> dict:
    """Full drop-off settlement using Win-Win Segment Split + sole-liability overshoot + commission."""
    wws = win_win_contract_fare(me, everyone)
    overshoot = _compute_overshoot(
        category=category,
        contracted_km=me.contracted_km,
        ridden_km=ridden_km,
        minutes_aboard=minutes_aboard,
        distance_from_destination_km=distance_from_destination_km,
    )
    overshoot_total = overshoot["total"] if overshoot else 0
    final = wws["contract_fare"] + overshoot_total
    commission = int(round(final * commission_pct / 100.0))
    driver_net = final - commission
    return {
        "algorithm": "hiways_win_win_v2",
        "agreed_fare": me.agreed_fare,
        "contract_fare": wws["contract_fare"],
        "savings": wws["savings"],
        "overshoot": overshoot,
        "solo_price": me.agreed_fare + overshoot_total,
        "share_ratio": wws["effective_ratio"],
        "segments": wws["segments"],
        "ridden_km": round(ridden_km, 2),
        "minutes_aboard": round(minutes_aboard, 1),
        "gps_fallback_used": ridden_km < MIN_RIDDEN_KM,
        "platform_commission": commission,
        "driver_net": driver_net,
        "final_fare": final,
    }
