import json
import uuid

import pytest

from app.services import fare, geo
from app.services.realtime import manager

DHAKA = (23.8103, 90.4125)
COMILLA = (23.4607, 91.1809)
FENI = (23.0159, 91.3976)
CTG = (22.3569, 91.7832)
COXS = (21.4272, 91.9780)
SYLHET = (24.8949, 91.8687)
RAJSHAHI = (24.3745, 88.6042)


def place(p, name=None):
    return {"name": name, "lat": p[0], "lng": p[1]}


def fair(category, a, b):
    return fare.estimate_fare(category, round(geo.haversine_km(*a, *b) * geo.ROAD_FACTOR, 1))["total"]


async def new_user(client, roles=("rider",), prefix="u"):
    name = f"{prefix}_{uuid.uuid4().hex[:8]}"
    r = await client.post(
        "/api/auth/register",
        json={"full_name": f"Test {name}", "username": name, "email": f"{name}@x.com", "password": "secret1", "roles": list(roles)},
    )
    assert r.status_code == 201, r.text
    d = r.json()
    return {"h": {"Authorization": f"Bearer {d['access_token']}"}, "id": d["user"]["id"]}


async def new_driver(client, category="sedan", plate="DHAKA-1234"):
    u = await new_user(client, ("driver",), "drv")
    r = await client.put("/api/drivers/me/vehicle", headers=u["h"], json={"category": category, "plate": plate, "model": "Axio"})
    assert r.status_code == 200, r.text
    return u


async def post_request(client, rider, a=DHAKA, b=CTG, offered=None, seats=1, category="sedan", **extra):
    body = {
        "category": category,
        "seats": seats,
        "pickup": place(a, "A"),
        "dropoff": place(b, "B"),
        "offered_fare": offered or fair(category, a, b),
        **extra,
    }
    return await client.post("/api/requests", headers=rider["h"], json=body)


async def make_request(client, rider, **kw):
    r = await post_request(client, rider, **kw)
    assert r.status_code == 201, r.text
    return r.json()


# --------------------------------------------------------------------------- creating requests


async def test_create_request_returns_estimate_and_validates(client):
    rider = await new_user(client)
    req = await make_request(client, rider)
    assert req["status"] == "open" and req["suggested_fare"] == req["offered_fare"]
    assert req["estimate"]["bid_min"] <= req["offered_fare"]

    ok = fair("sedan", DHAKA, CTG)
    assert (await post_request(client, rider, offered=ok + 1)).status_code == 422  # not a multiple of 5
    assert (await post_request(client, rider, offered=100)).status_code == 422  # far below fair
    assert (await post_request(client, rider, offered=ok * 5)).status_code == 422  # far above fair
    assert (await post_request(client, rider, category="nope", offered=1000)).status_code == 422
    assert (await post_request(client, rider, seats=5)).status_code == 422  # sedan carries 4
    assert (await post_request(client, rider, b=(23.8105, 90.4126), offered=500)).status_code == 422  # too close
    assert (await post_request(client, rider, distance_km=10)).status_code == 422  # routed distance impossible
    delhi = await post_request(client, rider, a=(28.61, 77.21), b=(28.70, 77.30), offered=1000)
    assert delhi.status_code == 422 and "Bangladesh" in delhi.json()["detail"]
    kathmandu_to_dhaka = await post_request(client, rider, a=(27.7, 85.3), b=DHAKA, offered=5000)
    assert kathmandu_to_dhaka.status_code == 422


async def test_driver_only_account_cannot_request_rides_and_rider_cannot_bid(client):
    driver_only = await new_user(client, ("driver",))
    r = await post_request(client, driver_only)
    assert r.status_code == 403
    rider = await new_user(client)
    req = await make_request(client, rider)
    assert (await client.post(f"/api/requests/{req['id']}/accept", headers=rider["h"])).status_code == 403
    assert (await client.get("/api/pool", headers=rider["h"])).status_code == 403


async def test_open_request_limit(client):
    rider = await new_user(client)
    for _ in range(5):
        await make_request(client, rider)
    assert (await post_request(client, rider)).status_code == 409


# --------------------------------------------------------------------------- pool and corridors


async def test_pool_needs_vehicle_and_matches_category(client):
    rider = await new_user(client)
    req = await make_request(client, rider)
    no_vehicle = await new_user(client, ("driver",))
    assert (await client.get("/api/pool", headers=no_vehicle["h"])).status_code == 409

    sedan = await new_driver(client, "sedan")
    mpv = await new_driver(client, "mpv", "DHAKA-9999")
    in_sedan = [r["id"] for r in (await client.get("/api/pool", headers=sedan["h"])).json()]
    in_mpv = [r["id"] for r in (await client.get("/api/pool", headers=mpv["h"])).json()]
    assert req["id"] in in_sedan and req["id"] not in in_mpv


async def test_corridor_filter_direction_and_radius(client):
    rider = await new_user(client)
    along = await make_request(client, rider, a=COMILLA, b=CTG)  # Dhaka to Chattogram corridor, right direction
    wrong_way = await make_request(client, rider, a=CTG, b=COMILLA)
    elsewhere = await make_request(client, rider, a=SYLHET, b=RAJSHAHI)

    driver = await new_driver(client)
    corr = await client.post(
        "/api/drivers/me/corridors", headers=driver["h"],
        json={"name": "Dhaka to Chattogram", "origin": place(DHAKA, "Dhaka"), "destination": place(CTG, "Chattogram"),
              "via": [place(COMILLA), place(FENI)], "width_km": 20},
    )
    assert corr.status_code == 201
    cid = corr.json()["id"]

    ids = lambda rows: {r["id"] for r in rows}  # noqa: E731
    everything = ids((await client.get("/api/pool", headers=driver["h"])).json())
    assert {along["id"], wrong_way["id"], elsewhere["id"]} <= everything  # the open pool shows all

    on_corridor = ids((await client.get(f"/api/pool?corridor_id={cid}", headers=driver["h"])).json())
    assert along["id"] in on_corridor
    assert wrong_way["id"] not in on_corridor and elsewhere["id"] not in on_corridor

    near = (await client.get(f"/api/pool?near_lat={COMILLA[0]}&near_lng={COMILLA[1]}&radius_km=10", headers=driver["h"])).json()
    assert along["id"] in ids(near) and elsewhere["id"] not in ids(near)
    assert near[0]["distance_to_pickup_km"] < 1

    assert (await client.get("/api/pool?near_lat=23", headers=driver["h"])).status_code == 422
    other = await new_driver(client, plate="X-1111")
    assert (await client.get(f"/api/pool?corridor_id={cid}", headers=other["h"])).status_code == 404  # not their corridor


async def test_corridor_crud(client):
    driver = await new_driver(client)
    body = {"name": "Route", "origin": place(DHAKA), "destination": place(CTG)}
    cid = (await client.post("/api/drivers/me/corridors", headers=driver["h"], json=body)).json()["id"]
    assert len((await client.get("/api/drivers/me/corridors", headers=driver["h"])).json()) == 1
    assert (await client.delete(f"/api/drivers/me/corridors/{cid}", headers=driver["h"])).status_code == 204
    assert (await client.get("/api/drivers/me/corridors", headers=driver["h"])).json() == []


# --------------------------------------------------------------------------- bidding


async def test_counter_bid_reject_then_accept(client):
    rider = await new_user(client)
    req = await make_request(client, rider)
    driver = await new_driver(client)
    offered = req["offered_fare"]

    assert (await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": offered})).status_code == 422  # use accept
    low = await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": 5})
    assert low.status_code == 422

    first = (await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": offered + 300})).json()
    assert first["status"] == "pending" and first["driver"]["vehicle"]["category"] == "sedan"

    # The passenger sees it and rejects. The original offer stays open.
    seen = (await client.get(f"/api/requests/{req['id']}/bids", headers=rider["h"])).json()
    assert [b["amount"] for b in seen] == [offered + 300]
    assert (await client.post(f"/api/bids/{first['id']}/reject", headers=rider["h"])).json()["request_status"] == "open"
    still = (await client.get(f"/api/requests/{req['id']}", headers=rider["h"])).json()
    assert still["status"] == "open" and still["offered_fare"] == offered

    # Same driver tries again; passenger accepts. The earlier pending bid of a driver is superseded.
    second = (await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": offered + 150})).json()
    third = (await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": offered + 100})).json()
    statuses = {b["id"]: b["status"] for b in (await client.get(f"/api/requests/{req['id']}/bids", headers=rider["h"])).json()}
    assert statuses[second["id"]] == "superseded" and statuses[third["id"]] == "pending"

    booked = await client.post(f"/api/bids/{third['id']}/accept", headers=rider["h"])
    assert booked.status_code == 200, booked.text
    bk = booked.json()
    assert bk["agreed_fare"] == offered + 100 and bk["status"] == "confirmed" and bk["joined_ongoing"] is False
    assert bk["driver"]["vehicle"]["plate"] == "DHAKA-1234"
    assert (await client.get(f"/api/requests/{req['id']}", headers=rider["h"])).json()["status"] == "matched"
    assert (await client.post(f"/api/bids/{third['id']}/accept", headers=rider["h"])).status_code == 409  # already decided


async def test_accepting_offer_confirms_immediately_and_only_one_driver_wins(client):
    rider = await new_user(client)
    req = await make_request(client, rider)
    d1, d2, d3 = await new_driver(client, plate="A-1111"), await new_driver(client, plate="B-2222"), await new_driver(client, plate="C-3333")

    loser_bid = (await client.post(f"/api/requests/{req['id']}/bids", headers=d3["h"], json={"amount": req["offered_fare"] + 200})).json()
    won = await client.post(f"/api/requests/{req['id']}/accept", headers=d1["h"])
    assert won.status_code == 201, won.text
    assert won.json()["agreed_fare"] == req["offered_fare"]

    lost = await client.post(f"/api/requests/{req['id']}/accept", headers=d2["h"])
    assert lost.status_code == 409
    late = await client.post(f"/api/requests/{req['id']}/bids", headers=d2["h"], json={"amount": req["offered_fare"] + 50})
    assert late.status_code == 409

    mine = (await client.get("/api/bids/mine", headers=d3["h"])).json()
    assert [b["status"] for b in mine if b["id"] == loser_bid["id"]] == ["rejected"]
    assert (await client.post(f"/api/bids/{loser_bid['id']}/accept", headers=rider["h"])).status_code == 409


async def test_cannot_bid_on_own_or_other_category_or_cancelled_request(client):
    both = await new_user(client, ("rider", "driver"))
    await client.put("/api/drivers/me/vehicle", headers=both["h"], json={"category": "sedan", "plate": "ME-1234"})
    own = await make_request(client, both)
    assert (await client.post(f"/api/requests/{own['id']}/accept", headers=both["h"])).status_code == 400

    rider = await new_user(client)
    req = await make_request(client, rider, category="microbus")
    sedan = await new_driver(client)
    assert (await client.post(f"/api/requests/{req['id']}/accept", headers=sedan["h"])).status_code == 409

    cancelled = await make_request(client, rider)
    bid = (await client.post(f"/api/requests/{cancelled['id']}/bids", headers=sedan["h"], json={"amount": cancelled["offered_fare"] + 100})).json()
    assert (await client.post(f"/api/requests/{cancelled['id']}/cancel", headers=rider["h"])).status_code == 200
    mine = {b["id"]: b["status"] for b in (await client.get("/api/bids/mine", headers=sedan["h"])).json()}
    assert mine[bid["id"]] == "expired"
    assert (await client.post(f"/api/requests/{cancelled['id']}/accept", headers=sedan["h"])).status_code == 409


async def test_driver_can_withdraw_and_others_cannot_touch_bids(client):
    rider, stranger = await new_user(client), await new_user(client)
    req = await make_request(client, rider)
    driver = await new_driver(client)
    bid = (await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": req["offered_fare"] + 100})).json()
    assert (await client.post(f"/api/bids/{bid['id']}/accept", headers=stranger["h"])).status_code == 404
    assert (await client.post(f"/api/bids/{bid['id']}/reject", headers=stranger["h"])).status_code == 404
    assert (await client.get(f"/api/requests/{req['id']}/bids", headers=stranger["h"])).status_code == 404
    other_driver = await new_driver(client, plate="Z-9999")
    assert (await client.post(f"/api/bids/{bid['id']}/withdraw", headers=other_driver["h"])).status_code == 404
    assert (await client.post(f"/api/bids/{bid['id']}/withdraw", headers=driver["h"])).json()["status"] == "withdrawn"
    assert (await client.post(f"/api/bids/{bid['id']}/accept", headers=rider["h"])).status_code == 409


# --------------------------------------------------------------------------- joining a ride


async def test_second_booking_joins_the_ongoing_ride_until_it_is_full(client):
    driver = await new_driver(client)  # a sedan: 4 seats
    r1, r2, r3 = await new_user(client), await new_user(client), await new_user(client)

    first = await make_request(client, r1, seats=2)
    b1 = (await client.post(f"/api/requests/{first['id']}/accept", headers=driver["h"])).json()
    assert b1["joined_ongoing"] is False

    second = await make_request(client, r2, a=COMILLA, b=CTG, seats=1)
    b2 = (await client.post(f"/api/requests/{second['id']}/accept", headers=driver["h"])).json()
    assert b2["joined_ongoing"] is True and b2["ride_id"] == b1["ride_id"]

    third = await make_request(client, r3, a=FENI, b=CTG, seats=2)  # 2 + 1 + 2 > 4 seats
    assert (await client.post(f"/api/requests/{third['id']}/accept", headers=driver["h"])).status_code == 409
    # the request is still open for someone else
    assert (await client.get(f"/api/requests/{third['id']}", headers=r3["h"])).json()["status"] == "open"

    ride = (await client.get("/api/rides/active", headers=driver["h"])).json()
    assert ride["id"] == b1["ride_id"] and ride["seats_taken"] == 3 and len(ride["bookings"]) == 2


# --------------------------------------------------------------------------- ride lifecycle and fares


async def ping(client, driver, ride_id, p):
    r = await client.post(f"/api/rides/{ride_id}/location", headers=driver["h"], json={"lat": p[0], "lng": p[1]})
    assert r.status_code == 200, r.text
    return r.json()["odometer_km"]


async def test_full_shared_ride_split_and_passenger_liability(client):
    driver = await new_driver(client)
    a, b = await new_user(client), await new_user(client)

    req_a = await make_request(client, a, a=DHAKA, b=CTG)
    bk_a = (await client.post(f"/api/requests/{req_a['id']}/accept", headers=driver["h"])).json()
    rid = bk_a["ride_id"]

    await ping(client, driver, rid, DHAKA)  # position while the ride is still open
    pick_a = await client.post(f"/api/rides/{rid}/bookings/{bk_a['id']}/pickup", headers=driver["h"])
    assert pick_a.json()["status"] == "onboard"
    assert (await client.get("/api/rides/active", headers=driver["h"])).json()["status"] == "in_progress"

    await ping(client, driver, rid, COMILLA)
    req_b = await make_request(client, b, a=COMILLA, b=CTG)
    bk_b = (await client.post(f"/api/requests/{req_b['id']}/accept", headers=driver["h"])).json()
    assert bk_b["joined_ongoing"] is True
    await client.post(f"/api/rides/{rid}/bookings/{bk_b['id']}/pickup", headers=driver["h"])

    await ping(client, driver, rid, FENI)
    await ping(client, driver, rid, CTG)
    # B gets off at Chattogram: B shared the entire ride with A (Win-Win Split: +15% driver bonus, ~42.5% rider savings)
    drop_b = (await client.post(f"/api/rides/{rid}/bookings/{bk_b['id']}/dropoff", headers=driver["h"], json={"lat": CTG[0], "lng": CTG[1]})).json()
    assert drop_b["status"] == "completed"
    assert 0.50 < drop_b["fare_detail"]["share_ratio"] < 0.75
    assert drop_b["final_fare"] < req_b["offered_fare"]
    assert drop_b["fare_detail"]["overshoot"] is None

    # B is gone: A is alone for the rest of the ride
    await ping(client, driver, rid, COXS)
    drop_a = (await client.post(f"/api/rides/{rid}/bookings/{bk_a['id']}/dropoff", headers=driver["h"], json={"lat": CTG[0], "lng": CTG[1]})).json()
    ratio_a = drop_a["fare_detail"]["share_ratio"]
    assert 0.5 < ratio_a < 1.0  # shared a stretch with B, alone for the rest
    assert drop_a["final_fare"] < req_a["offered_fare"]

    done = await client.post(f"/api/rides/{rid}/complete", headers=driver["h"])
    assert done.json()["status"] == "completed"
    assert (await client.get("/api/rides/active", headers=driver["h"])).json() is None

    mine = (await client.get("/api/bookings/mine", headers=b["h"])).json()
    assert mine[0]["final_fare"] == drop_b["final_fare"] and mine[0]["driver"]["vehicle"]["plate"]


async def test_solo_passenger_pays_exactly_the_agreed_price(client):
    driver = await new_driver(client)
    rider = await new_user(client)
    req = await make_request(client, rider, a=DHAKA, b=COMILLA)
    bk = (await client.post(f"/api/requests/{req['id']}/accept", headers=driver["h"])).json()
    rid = bk["ride_id"]
    await ping(client, driver, rid, DHAKA)
    await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/pickup", headers=driver["h"])
    await ping(client, driver, rid, COMILLA)
    out = (await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/dropoff", headers=driver["h"], json={"lat": COMILLA[0], "lng": COMILLA[1]})).json()
    assert out["final_fare"] == req["offered_fare"] and out["fare_detail"]["share_ratio"] == 1.0


async def test_riding_past_the_destination_adds_an_overshoot_charge(client):
    driver = await new_driver(client)
    rider = await new_user(client)
    req = await make_request(client, rider, a=DHAKA, b=COMILLA)  # short trip booked
    bk = (await client.post(f"/api/requests/{req['id']}/accept", headers=driver["h"])).json()
    rid = bk["ride_id"]
    await ping(client, driver, rid, DHAKA)
    await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/pickup", headers=driver["h"])
    await ping(client, driver, rid, COMILLA)
    await ping(client, driver, rid, FENI)
    await ping(client, driver, rid, CTG)  # carries on to Chattogram, far beyond Comilla
    out = (await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/dropoff", headers=driver["h"], json={"lat": CTG[0], "lng": CTG[1]})).json()
    over = out["fare_detail"]["overshoot"]
    assert over and over["extra_km"] > 50
    assert out["final_fare"] == req["offered_fare"] + over["total"] > req["offered_fare"]


async def test_dropoff_pickup_and_complete_rules(client):
    driver = await new_driver(client)
    r1, r2 = await new_user(client), await new_user(client)
    q1, q2 = await make_request(client, r1), await make_request(client, r2, a=COMILLA, b=CTG)
    b1 = (await client.post(f"/api/requests/{q1['id']}/accept", headers=driver["h"])).json()
    b2 = (await client.post(f"/api/requests/{q2['id']}/accept", headers=driver["h"])).json()
    rid = b1["ride_id"]

    assert (await client.post(f"/api/rides/{rid}/bookings/{b1['id']}/dropoff", headers=driver["h"], json={})).status_code == 409  # not aboard
    assert (await client.post(f"/api/rides/{rid}/bookings/{b1['id']}/pickup", headers=driver["h"])).status_code == 200
    assert (await client.post(f"/api/rides/{rid}/bookings/{b1['id']}/pickup", headers=driver["h"])).status_code == 409  # twice
    assert (await client.post(f"/api/rides/{rid}/complete", headers=driver["h"])).status_code == 409  # someone on board

    other = await new_driver(client, plate="Q-1111")
    assert (await client.post(f"/api/rides/{rid}/location", headers=other["h"], json={"lat": 23, "lng": 90})).status_code == 404

    await client.post(f"/api/rides/{rid}/bookings/{b1['id']}/dropoff", headers=driver["h"], json={})
    done = (await client.post(f"/api/rides/{rid}/complete", headers=driver["h"])).json()
    states = {b["id"]: b["status"] for b in done["bookings"]}
    assert states[b1["id"]] == "completed" and states[b2["id"]] == "cancelled"  # never picked up
    assert (await client.post(f"/api/rides/{rid}/complete", headers=driver["h"])).status_code == 409


async def test_cancelling_a_booking_frees_the_seats(client):
    driver = await new_driver(client)
    r1, r2 = await new_user(client), await new_user(client)
    q1 = await make_request(client, r1, seats=4)
    b1 = (await client.post(f"/api/requests/{q1['id']}/accept", headers=driver["h"])).json()
    q2 = await make_request(client, r2, a=COMILLA, b=CTG)
    assert (await client.post(f"/api/requests/{q2['id']}/accept", headers=driver["h"])).status_code == 409  # full

    assert (await client.post(f"/api/bookings/{b1['id']}/cancel", headers=r2["h"])).status_code == 404
    assert (await client.post(f"/api/bookings/{b1['id']}/cancel", headers=r1["h"])).json()["status"] == "cancelled"
    assert (await client.get(f"/api/requests/{q1['id']}", headers=r1["h"])).json()["status"] == "cancelled"
    assert (await client.post(f"/api/requests/{q2['id']}/accept", headers=driver["h"])).status_code == 201  # room again


async def test_passenger_can_view_their_ride_but_strangers_cannot(client):
    driver = await new_driver(client)
    rider, stranger = await new_user(client), await new_user(client)
    req = await make_request(client, rider)
    bk = (await client.post(f"/api/requests/{req['id']}/accept", headers=driver["h"])).json()
    await ping(client, driver, bk["ride_id"], DHAKA)
    seen = (await client.get(f"/api/rides/{bk['ride_id']}", headers=rider["h"])).json()
    assert seen["driver"]["vehicle"]["plate"] and seen["ride"]["location"]["lat"] == DHAKA[0]
    assert (await client.get(f"/api/rides/{bk['ride_id']}", headers=stranger["h"])).status_code == 404
    assert (await client.get(f"/api/bookings/{bk['id']}", headers=stranger["h"])).status_code == 404


# --------------------------------------------------------------------------- real-time events


class FakeSocket:
    def __init__(self):
        self.events = []

    async def send_json(self, event):
        # a real WebSocket serialises to JSON: fail here too if an event is not JSON-safe (e.g. a raw datetime)
        self.events.append(json.loads(json.dumps(event)))

    def types(self):
        return [e["type"] for e in self.events]


async def test_events_reach_the_right_people(client):
    rider = await new_user(client)
    driver = await new_driver(client)
    other_category = await new_driver(client, "mpv", "M-1")
    s_rider, s_driver, s_other = FakeSocket(), FakeSocket(), FakeSocket()
    manager.register(rider["id"], s_rider)
    manager.register(driver["id"], s_driver, "sedan")
    manager.register(other_category["id"], s_other, "mpv")
    try:
        req = await make_request(client, rider)
        assert "request.new" in s_driver.types() and "request.new" not in s_other.types()
        assert "request.new" not in s_rider.types()

        await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": req["offered_fare"] + 100})
        counter = next(e for e in s_rider.events if e["type"] == "bid.countered")
        assert counter["data"]["amount"] == req["offered_fare"] + 100

        await client.post(f"/api/bids/{counter['data']['id']}/accept", headers=rider["h"])
        assert "booking.confirmed" in s_rider.types() and "booking.confirmed" in s_driver.types()

        ride_id = next(e for e in s_rider.events if e["type"] == "booking.confirmed")["data"]["ride_id"]
        await ping(client, driver, ride_id, DHAKA)
        assert "ride.location" in s_rider.types()
    finally:
        for uid, s in ((rider["id"], s_rider), (driver["id"], s_driver), (other_category["id"], s_other)):
            manager.unregister(uid, s)


async def test_dead_socket_is_dropped_without_breaking_requests(client):
    class Dead:
        async def send_json(self, event):
            raise RuntimeError("closed")

    rider = await new_user(client)
    driver = await new_driver(client)
    dead = Dead()
    manager.register(driver["id"], dead, "sedan")
    await make_request(client, rider)  # must not raise
    assert driver["id"] not in manager.online_users()


async def test_vehicle_validation(client):
    driver = await new_user(client, ("driver",))
    bad = await client.put("/api/drivers/me/vehicle", headers=driver["h"], json={"category": "sedan", "plate": "X-1", "seats": 3})
    assert bad.status_code == 422  # plate too short
    assert (await client.put("/api/drivers/me/vehicle", headers=driver["h"], json={"category": "coaster", "plate": "COA-100", "seats": 5})).status_code == 422
    ok = await client.put("/api/drivers/me/vehicle", headers=driver["h"], json={"category": "microbus", "plate": "mic-100"})
    assert ok.json()["plate"] == "MIC-100" and ok.json()["seats"] == 11
