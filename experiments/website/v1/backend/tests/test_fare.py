import pytest

from app.services import fare


@pytest.mark.parametrize("key", list(fare.RATE_CARDS))
def test_per_km_stays_inside_rate_card_and_falls_with_distance(key):
    card = fare.RATE_CARDS[key]
    assert fare.per_km_rate(card, 5) == card.fare_max
    assert fare.per_km_rate(card, 500) == card.fare_min
    rates = [fare.per_km_rate(card, d) for d in (10, 30, 60, 120, 200, 300)]
    assert rates == sorted(rates, reverse=True)
    assert all(card.fare_min <= r <= card.fare_max for r in rates)


@pytest.mark.parametrize("key", list(fare.RATE_CARDS))
@pytest.mark.parametrize("km", [10, 30, 80, 150, 300, 450])
def test_driver_always_covers_costs(key, km):
    est = fare.estimate_fare(key, km)
    assert est["total"] > est["driver_floor"]
    assert est["bid_min"] >= est["driver_floor"]
    assert est["bid_min"] <= est["total"] <= est["bid_max"]


def test_time_is_only_charged_for_delay():
    on_time = fare.estimate_fare("sedan", 100)  # free flow = 120 min
    same = fare.estimate_fare("sedan", 100, duration_min=100)  # faster than free flow
    jam = fare.estimate_fare("sedan", 100, duration_min=180)  # 60 min of delay
    assert on_time["time_charge"] == 0
    assert same["total"] == on_time["total"]
    assert jam["delay_min"] == 60
    assert jam["total"] > on_time["total"]
    assert jam["time_charge"] == pytest.approx(60 * on_time["per_minute"], abs=5)


def test_minimum_fare_applies_to_tiny_trips():
    est = fare.estimate_fare("sedan", 0.5)
    assert est["total"] == est["minimum_fare"]


def test_invalid_input():
    with pytest.raises(ValueError):
        fare.estimate_fare("sedan", 0)
    with pytest.raises(ValueError):
        fare.estimate_fare("rocket", 10)


def test_split_fares_leaving_passenger_stops_paying():
    # Route with 3 stops-to-stop legs of 50 km each. A rides the whole route,
    # B gets off after the first leg, C joins for the last two legs.
    result = fare.split_fares(
        [50, 50, 50],
        [
            {"id": "A", "board": 0, "alight": 3},
            {"id": "B", "board": 0, "alight": 1},
            {"id": "C", "board": 1, "alight": 3},
        ],
        "sedan",
    )
    seg = result["segments"]
    assert seg[0]["passengers"] == ["A", "B"]
    assert seg[1]["passengers"] == ["A", "C"]
    assert seg[2]["passengers"] == ["A", "C"]
    # A pays half of leg 0 and half of legs 1 and 2; B and C only pay for what they used.
    leg = seg[0]["cost"]
    totals = result["passenger_totals"]
    assert totals["A"] == pytest.approx(leg / 2 + leg, abs=10)
    assert totals["B"] == pytest.approx(leg / 2, abs=5)
    assert totals["C"] == pytest.approx(leg, abs=5)
    # Everybody together pays the whole route (to the rounding step).
    assert sum(totals.values()) == pytest.approx(3 * leg, abs=15)
    assert result["uncovered_cost"] == 0


def test_split_solo_passenger_pays_full_route():
    result = fare.split_fares([60, 40], [{"id": "A", "board": 0, "alight": 2}], "sedan")
    expected = fare.estimate_fare("sedan", 100)["distance_charge"]
    assert result["passenger_totals"]["A"] == pytest.approx(expected, abs=5)


def test_split_validates_stops():
    with pytest.raises(ValueError):
        fare.split_fares([10], [{"id": "A", "board": 0, "alight": 5}], "sedan")


def test_overshoot_charges_extra_distance_and_delay():
    quiet = fare.overshoot_fare("sedan", 100, 20, 24)  # 24 min = free flow for 20 km
    slow = fare.overshoot_fare("sedan", 100, 20, 54)  # 30 min of delay
    assert quiet["time_charge"] == 0
    assert quiet["total"] > 0
    assert slow["time_charge"] > 0
    assert slow["total"] > quiet["total"]
    assert fare.overshoot_fare("sedan", 100, 0, 0)["total"] == 0
