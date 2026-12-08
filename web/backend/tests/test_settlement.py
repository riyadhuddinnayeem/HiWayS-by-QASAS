import pytest

from app.services import fare, geo
from app.services.settlement import Aboard, final_fare, share_ratio

DHAKA = (23.8103, 90.4125)
COMILLA = (23.4607, 91.1809)
CTG = (22.3569, 91.7832)


def test_haversine_dhaka_chattogram():
    assert geo.haversine_km(*DHAKA, *CTG) == pytest.approx(213, abs=6)
    assert geo.road_distance_km(*DHAKA, *CTG) == pytest.approx(geo.haversine_km(*DHAKA, *CTG) * 1.25)


FENI = (23.0159, 91.3976)
STRAIGHT = [DHAKA, CTG]
HIGHWAY = [DHAKA, COMILLA, FENI, CTG]  # the real road bends north through Comilla


def test_straight_line_corridor_misses_a_bending_highway_but_waypoints_fix_it():
    assert not geo.corridor_matches(STRAIGHT, 15, COMILLA, FENI)  # Comilla is ~50 km off the straight line
    assert geo.corridor_matches(HIGHWAY, 15, COMILLA, FENI)


def test_corridor_direction_and_width():
    assert geo.corridor_matches(HIGHWAY, 15, COMILLA, CTG)
    assert not geo.corridor_matches(HIGHWAY, 15, CTG, COMILLA)  # opposite direction
    assert not geo.corridor_matches(HIGHWAY, 15, (24.9, 91.87), (24.4, 88.6))  # Sylhet to Rajshahi: far away
    assert not geo.corridor_matches(HIGHWAY, 15, COMILLA, COMILLA)  # same spot: no direction


def test_polyline_progress_increases_along_the_route():
    d1, p1 = geo.polyline_position(HIGHWAY, *COMILLA)
    d2, p2 = geo.polyline_position(HIGHWAY, *FENI)
    assert d1 < 1 and d2 < 1 and 0 < p1 < p2 < 1


def test_point_to_segment_clamps_to_ends():
    d, t = geo.point_to_segment(24.5, 90.4, *DHAKA, *CTG)  # north of Dhaka, behind the start
    assert t == 0.0 and d > 50


def test_solo_passenger_ratio_is_one():
    me = Aboard(1, 0.0)
    assert share_ratio(me, [me], 100.0) == pytest.approx(1.0)


def test_two_identical_passengers_split_equally():
    a, b = Aboard(1, 0.0), Aboard(1, 0.0)
    assert share_ratio(a, [a, b], 100.0) == pytest.approx(0.5)
    assert share_ratio(b, [a, b], 100.0) == pytest.approx(0.5)


def test_segment_rule_with_joiner_and_leaver():
    # A: 0-90 km. B boards at 30 and leaves at 60. C boards at 60 and is still aboard.
    a = Aboard(1, 0.0)
    b = Aboard(1, 30.0, 60.0)
    c = Aboard(1, 60.0)
    everyone = [a, b, c]
    # A: 30 km alone, 30 km with B, 30 km with C  -> (30 + 15 + 15) / 90
    assert share_ratio(a, everyone, 90.0) == pytest.approx(60 / 90)
    # B shared its whole ride with A
    assert share_ratio(Aboard(1, 30.0), [a, Aboard(1, 30.0)], 60.0) == pytest.approx(0.5)


def test_seat_weighted_shares():
    group = Aboard(2, 0.0)
    single = Aboard(1, 0.0)
    assert share_ratio(group, [group, single], 50.0) == pytest.approx(2 / 3)
    assert share_ratio(single, [group, single], 50.0) == pytest.approx(1 / 3)


def test_no_odometer_falls_back_to_full_price():
    me = Aboard(1, 0.0)
    assert share_ratio(me, [me, Aboard(1, 0.0)], 0.0) == 1.0


def test_final_fare_solo_equals_agreed():
    d = final_fare(category="sedan", agreed_fare=3400, contracted_km=100, ridden_km=95, minutes_aboard=130,
                   distance_from_destination_km=0.4, ratio=1.0)
    assert d["final_fare"] == 3400 and d["overshoot"] is None


def test_final_fare_applies_share_ratio():
    d = final_fare(category="sedan", agreed_fare=3400, contracted_km=100, ridden_km=100, minutes_aboard=120,
                   distance_from_destination_km=0.0, ratio=0.5)
    assert d["final_fare"] == 1700


def test_overshoot_adds_engine_charge():
    d = final_fare(category="sedan", agreed_fare=3000, contracted_km=100, ridden_km=140, minutes_aboard=200,
                   distance_from_destination_km=38, ratio=1.0)
    extra = fare.overshoot_fare("sedan", 100, 40, 200 - fare.free_flow_minutes(100))
    assert d["overshoot"]["total"] == extra["total"] > 0
    assert d["final_fare"] == 3000 + extra["total"]


def test_no_overshoot_when_exit_is_near_destination_or_within_tolerance():
    near = final_fare(category="sedan", agreed_fare=3000, contracted_km=100, ridden_km=140, minutes_aboard=200,
                      distance_from_destination_km=1.0, ratio=1.0)
    tolerance = final_fare(category="sedan", agreed_fare=3000, contracted_km=100, ridden_km=105, minutes_aboard=200,
                           distance_from_destination_km=30, ratio=1.0)
    unknown = final_fare(category="sedan", agreed_fare=3000, contracted_km=100, ridden_km=140, minutes_aboard=200,
                         distance_from_destination_km=None, ratio=1.0)
    assert near["overshoot"] is None and tolerance["overshoot"] is None and unknown["overshoot"] is None
