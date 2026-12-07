import asyncio
from datetime import timedelta

import pytest
from sqlalchemy import create_engine, select, text, update

from app.database import SessionLocal, upgrade_schema
from app.models import Booking, Rating, User
from app.permissions import ALL_PERMISSIONS
from app.services import ratings as rules
from app.services.realtime import manager
from app.services.serialize import now

from .conftest import login
from .test_bidding import COMILLA, DHAKA, FakeSocket, make_request, new_driver, new_user, ping
from .test_scheduling import accept


async def finished_trip(client, rider=None, driver=None):
    """A completed trip: request, accepted, picked up and dropped off."""
    rider = rider or await new_user(client)
    driver = driver or await new_driver(client)
    req = await make_request(client, rider, a=DHAKA, b=COMILLA)
    bk = await accept(client, driver, req)
    rid = bk["ride_id"]
    await ping(client, driver, rid, DHAKA)
    assert (await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/pickup", headers=driver["h"])).status_code == 200
    await ping(client, driver, rid, COMILLA)
    done = await client.post(f"/api/rides/{rid}/bookings/{bk['id']}/dropoff", headers=driver["h"], json={"lat": COMILLA[0], "lng": COMILLA[1]})
    assert done.status_code == 200, done.text
    return {"rider": rider, "driver": driver, "booking": bk["id"], "ride": rid}


def rate(client, who, booking, stars=5, **extra):
    return client.post(f"/api/bookings/{booking}/rating", headers=who["h"], json={"stars": stars, **extra})


async def make_admin(client, perms):
    """A throw-away admin with the given permissions, created by the starter admin."""
    admin_user = await login(client, "admin@gmail.com", "test-admin-pw")
    import uuid

    name = f"adm_{uuid.uuid4().hex[:8]}"
    r = await client.post("/api/admin/admins", headers=admin_user, json={"full_name": "Test Admin", "username": name, "email": f"{name}@x.com", "password": "secret1", "permissions": perms})
    assert r.status_code == 201, r.text
    return await login(client, name, "secret1")


# --------------------------------------------------------------------------- the rules


async def test_both_sides_can_rate_once_after_the_trip(client):
    t = await finished_trip(client)
    first = await rate(client, t["rider"], t["booking"], 5, comment="  Smooth and on time  ")
    assert first.status_code == 201
    assert first.json()["stars"] == 5 and first.json()["comment"] == "Smooth and on time"
    assert (await rate(client, t["rider"], t["booking"], 1)).status_code == 409  # only once, and it cannot be changed
    assert (await rate(client, t["driver"], t["booking"], 4)).status_code == 201  # the other side is independent
    assert (await rate(client, t["driver"], t["booking"], 2)).status_code == 409

    async with SessionLocal() as db:
        rows = (await db.scalars(select(Rating).where(Rating.booking_id == t["booking"]).order_by(Rating.id))).all()
    assert [(r.ratee_role, r.stars) for r in rows] == [("driver", 5), ("passenger", 4)]
    assert rows[0].ratee_id == t["driver"]["id"] and rows[1].ratee_id == t["rider"]["id"]


async def test_cannot_rate_before_the_trip_is_finished_or_if_it_was_cancelled(client):
    rider, driver = await new_user(client), await new_driver(client)
    req = await make_request(client, rider, a=DHAKA, b=COMILLA)
    bk = await accept(client, driver, req)
    too_early = await rate(client, rider, bk["id"])
    assert too_early.status_code == 409 and "not finished" in too_early.json()["detail"]
    await ping(client, driver, bk["ride_id"], DHAKA)
    await client.post(f"/api/rides/{bk['ride_id']}/bookings/{bk['id']}/pickup", headers=driver["h"])
    assert (await rate(client, driver, bk["id"])).status_code == 409  # on board, not yet dropped off

    other = await new_user(client)
    req2 = await make_request(client, other, a=DHAKA, b=COMILLA)
    bk2 = await accept(client, await new_driver(client), req2)
    assert (await client.post(f"/api/bookings/{bk2['id']}/cancel", headers=other["h"])).status_code == 200
    assert (await rate(client, other, bk2["id"])).status_code == 409  # a cancelled trip cannot be rated


async def test_strangers_cannot_rate_or_even_see_the_trip(client):
    t = await finished_trip(client)
    stranger = await new_user(client)
    assert (await rate(client, stranger, t["booking"])).status_code == 404
    assert (await client.get(f"/api/bookings/{t['booking']}/rating", headers=stranger["h"])).status_code == 404
    assert (await rate(client, t["rider"], 999999)).status_code == 404
    unauth = await client.post(f"/api/bookings/{t['booking']}/rating", json={"stars": 5})
    assert unauth.status_code == 401


@pytest.mark.parametrize("body", [{"stars": 0}, {"stars": 6}, {"stars": -1}, {"stars": 4.5}, {"stars": "5"}, {"stars": True}, {}, {"stars": 5, "comment": "x" * 501}, {"stars": 5, "extra": 1}])
async def test_bad_input_is_refused(client, body):
    t = await finished_trip(client)
    r = await client.post(f"/api/bookings/{t['booking']}/rating", headers=t["rider"]["h"], json=body)
    assert r.status_code == 422, r.text
    ok = await rate(client, t["rider"], t["booking"], 3)  # the refused attempts left nothing behind
    assert ok.status_code == 201


async def test_comments_are_cleaned(client):
    t = await finished_trip(client)
    r = await rate(client, t["rider"], t["booking"], 4, comment="  \x00nice\x07 ride\n ")
    assert r.json()["comment"] == "nice ride"
    t2 = await finished_trip(client)
    blank = await rate(client, t2["rider"], t2["booking"], 4, comment="   \n ")
    assert blank.json()["comment"] is None


async def test_the_rating_period_ends_14_days_after_the_drop_off(client):
    t = await finished_trip(client)
    async with SessionLocal() as db:
        await db.execute(update(Booking).where(Booking.id == t["booking"]).values(alight_time=now() - rules.RATING_WINDOW - timedelta(minutes=1)))
        await db.commit()
    late = await rate(client, t["rider"], t["booking"])
    assert late.status_code == 409 and "14-day" in late.json()["detail"]
    state = (await client.get(f"/api/bookings/{t['booking']}/rating", headers=t["rider"]["h"])).json()
    assert state["can_rate"] is False and state["reason"]
    assert (await client.get("/api/ratings/pending", headers=t["rider"]["h"])).json() == []

    async with SessionLocal() as db:  # one minute inside the period is fine
        await db.execute(update(Booking).where(Booking.id == t["booking"]).values(alight_time=now() - rules.RATING_WINDOW + timedelta(minutes=1)))
        await db.commit()
    assert (await rate(client, t["rider"], t["booking"])).status_code == 201


async def test_two_requests_at_once_give_one_rating(client):
    t = await finished_trip(client)
    results = await asyncio.gather(*[rate(client, t["rider"], t["booking"], 5) for _ in range(5)])
    codes = sorted(r.status_code for r in results)
    assert codes.count(201) == 1 and codes.count(409) == 4
    async with SessionLocal() as db:
        assert len((await db.scalars(select(Rating).where(Rating.booking_id == t["booking"]))).all()) == 1


# --------------------------------------------------------------------------- what the screens ask


async def test_what_i_can_do_about_a_trip(client):
    t = await finished_trip(client)
    state = (await client.get(f"/api/bookings/{t['booking']}/rating", headers=t["rider"]["h"])).json()
    assert state["rate"] == "driver" and state["can_rate"] and state["mine"] is None and state["deadline"]
    assert (await client.get(f"/api/bookings/{t['booking']}/rating", headers=t["driver"]["h"])).json()["rate"] == "passenger"
    await rate(client, t["rider"], t["booking"], 4)
    state = (await client.get(f"/api/bookings/{t['booking']}/rating", headers=t["rider"]["h"])).json()
    assert state["can_rate"] is False and state["mine"]["stars"] == 4 and "already" in state["reason"]


async def test_pending_lists_only_trips_i_have_not_rated(client):
    t1, t2 = await finished_trip(client), None
    driver = t1["driver"]
    t2 = await finished_trip(client, driver=driver)
    pending = (await client.get("/api/ratings/pending", headers=driver["h"])).json()
    assert [p["booking_id"] for p in pending] == [t2["booking"], t1["booking"]]  # newest first
    assert all(p["rate"] == "passenger" and p["person"]["first_name"] and p["pickup_name"] for p in pending)
    await rate(client, driver, t2["booking"], 5)
    assert [p["booking_id"] for p in (await client.get("/api/ratings/pending", headers=driver["h"])).json()] == [t1["booking"]]
    mine = (await client.get("/api/ratings/pending", headers=t1["rider"]["h"])).json()
    assert [(p["booking_id"], p["rate"]) for p in mine] == [(t1["booking"], "driver")]
    assert (await client.get("/api/ratings/pending", headers=(await new_user(client))["h"])).json() == []
    assert (await client.get("/api/ratings/pending")).status_code == 401


async def test_summaries_count_each_role_separately(client):
    driver = await new_driver(client)
    rider = await new_user(client, ("rider", "driver"))
    trips = [await finished_trip(client, driver=driver) for _ in range(3)]
    for stars, t in zip((5, 4, 4), trips):
        assert (await rate(client, t["rider"], t["booking"], stars)).status_code == 201
    me = (await client.get("/api/ratings/me", headers=driver["h"])).json()
    assert me["as_driver"]["count"] == 3 and me["as_driver"]["avg"] == 4.3
    assert me["as_driver"]["distribution"] == {"1": 0, "2": 0, "3": 0, "4": 2, "5": 1}
    assert me["as_passenger"] == {"avg": None, "count": 0, "distribution": {str(n): 0 for n in range(1, 6)}}

    # a person who is both: the passenger side is a separate score
    other_driver = await new_driver(client)
    t = await finished_trip(client, rider=rider, driver=other_driver)
    await rate(client, other_driver, t["booking"], 2, comment="Late")
    both = (await client.get("/api/ratings/me", headers=rider["h"])).json()
    assert both["as_passenger"]["avg"] == 2.0 and both["as_driver"]["count"] == 0


async def test_received_ratings_show_comments_only_to_the_person_rated(client):
    t = await finished_trip(client)
    await rate(client, t["rider"], t["booking"], 4, comment="Careful driver")
    mine = (await client.get("/api/ratings/me", headers=t["driver"]["h"])).json()
    assert mine["total"] == 1 and mine["received"][0]["comment"] == "Careful driver"
    assert mine["received"][0]["from"] == {"first_name": "Test"} and mine["received"][0]["as"] == "driver"
    public = (await client.get(f"/api/users/{t['driver']['id']}/ratings", headers=(await new_user(client))["h"])).json()
    assert public["as_driver"]["avg"] == 4.0 and public["as_driver"]["count"] == 1
    assert "Careful" not in str(public)  # never shown to other people
    assert (await client.get("/api/users/999999/ratings", headers=t["rider"]["h"])).status_code == 404
    assert (await client.get(f"/api/users/{t['driver']['id']}/ratings")).status_code == 401
    paged = (await client.get("/api/ratings/me?limit=1&offset=1", headers=t["driver"]["h"])).json()
    assert paged["received"] == [] and paged["total"] == 1
    assert (await client.get("/api/ratings/me?limit=0", headers=t["driver"]["h"])).status_code == 422


async def test_ratings_appear_next_to_names_in_the_bidding_screens(client):
    driver = await new_driver(client)
    for stars in (5, 3):
        t = await finished_trip(client, driver=driver)
        await rate(client, t["rider"], t["booking"], stars)
    passenger = await new_user(client)
    done = await finished_trip(client, rider=passenger, driver=driver)
    await rate(client, driver, done["booking"], 4)

    req = await make_request(client, passenger, a=DHAKA, b=COMILLA)
    pool = (await client.get("/api/pool", headers=driver["h"])).json()
    assert next(p for p in pool if p["id"] == req["id"])["passenger"]["rating"] == {"avg": 4.0, "count": 1}

    await client.post(f"/api/requests/{req['id']}/bids", headers=driver["h"], json={"amount": req["offered_fare"] + 100})
    bids = (await client.get(f"/api/requests/{req['id']}/bids", headers=passenger["h"])).json()
    assert bids[0]["driver"]["rating"] == {"avg": 4.0, "count": 2}  # the 5 and the 3 (the third trip is not rated yet)
    bk = (await client.post(f"/api/bids/{bids[0]['id']}/accept", headers=passenger["h"])).json()
    assert bk["driver"]["rating"] == {"avg": 4.0, "count": 2} and bk["my_rating"] is None

    mine = (await client.get("/api/bookings/mine", headers=passenger["h"])).json()
    assert {m["id"]: m["my_rating"] for m in mine}[done["booking"]] is None  # the passenger has not rated this driver yet
    await rate(client, passenger, done["booking"], 5)
    mine = (await client.get("/api/bookings/mine", headers=passenger["h"])).json()
    assert {m["id"]: m["my_rating"] for m in mine}[done["booking"]] == 5
    ride = (await client.get(f"/api/rides/{done['ride']}", headers=driver["h"])).json()
    # the trips joined one running ride, so pick this passenger's booking
    entry = next(b for b in ride["bookings"] if b["id"] == done["booking"])
    assert entry["my_rating"] == 4 and entry["passenger"]["rating"] == {"avg": 4.0, "count": 1}


async def test_a_rating_is_pushed_to_the_person_rated(client):
    t = await finished_trip(client)
    s = FakeSocket()
    manager.register(t["driver"]["id"], s, "sedan")
    try:
        await rate(client, t["rider"], t["booking"], 5, comment="private words")
        event = next(e for e in s.events if e["type"] == "rating.received")
        assert event["data"] == {"booking_id": t["booking"], "stars": 5, "as": "driver"}  # no comment in the push
    finally:
        manager.unregister(t["driver"]["id"], s)


# --------------------------------------------------------------------------- moderation


async def test_an_admin_can_hide_a_rating_and_it_stops_counting(client):
    driver = await new_driver(client)
    t1, t2 = await finished_trip(client, driver=driver), await finished_trip(client, driver=driver)
    await rate(client, t1["rider"], t1["booking"], 5)
    bad = (await rate(client, t2["rider"], t2["booking"], 1, comment="rude text")).json()
    assert (await client.get("/api/ratings/me", headers=driver["h"])).json()["as_driver"]["avg"] == 3.0

    admin = await make_admin(client, ["moderate_ratings"])
    listing = (await client.get("/api/admin/ratings?max_stars=2&with_comment=true", headers=admin)).json()
    item = next(i for i in listing["items"] if i["id"] == bad["id"])
    assert item["rater"]["username"].startswith("u_") and item["ratee"]["id"] == driver["id"] and item["comment"] == "rude text"

    hidden = await client.post(f"/api/admin/ratings/{bad['id']}/visibility", headers=admin, json={"hidden": True, "reason": "abusive language"})
    assert hidden.status_code == 200 and hidden.json()["is_hidden"] and hidden.json()["hidden_reason"] == "abusive language"
    me = (await client.get("/api/ratings/me", headers=driver["h"])).json()
    assert me["as_driver"]["avg"] == 5.0 and me["total"] == 1 and all(r["id"] != bad["id"] for r in me["received"])
    assert [i["id"] for i in (await client.get("/api/admin/ratings?hidden=true", headers=admin)).json()["items"]] == [bad["id"]]
    # the person who gave it still cannot give another one
    assert (await rate(client, t2["rider"], t2["booking"], 5)).status_code == 409

    shown = await client.post(f"/api/admin/ratings/{bad['id']}/visibility", headers=admin, json={"hidden": False})
    assert shown.json()["is_hidden"] is False and shown.json()["hidden_reason"] is None
    assert (await client.get("/api/ratings/me", headers=driver["h"])).json()["as_driver"]["avg"] == 3.0
    assert (await client.post("/api/admin/ratings/999999/visibility", headers=admin, json={"hidden": True})).status_code == 404


async def test_only_admins_with_the_permission_can_moderate(client):
    t = await finished_trip(client)
    r = (await rate(client, t["rider"], t["booking"], 1)).json()
    nobody = await make_admin(client, ["view_reports"])
    assert (await client.get("/api/admin/ratings", headers=nobody)).status_code == 403
    assert (await client.post(f"/api/admin/ratings/{r['id']}/visibility", headers=nobody, json={"hidden": True})).status_code == 403
    assert (await client.get("/api/admin/ratings", headers=t["rider"]["h"])).status_code == 403  # an ordinary user
    assert (await client.get("/api/admin/ratings")).status_code == 401
    assert "moderate_ratings" in [p["code"] for p in (await client.get("/api/admin/permissions", headers=await login(client, "admin@gmail.com", "test-admin-pw"))).json()]


async def test_starter_admins_can_moderate(client):
    admin_user = await login(client, "admin@gmail.com", "test-admin-pw")
    assert (await client.get("/api/admin/ratings", headers=admin_user)).status_code == 200


# --------------------------------------------------------------------------- the database


async def test_the_database_itself_refuses_bad_ratings(client):
    from sqlalchemy.exc import IntegrityError

    t = await finished_trip(client)
    rider_id = t["rider"]["id"]
    async with SessionLocal() as db:
        db.add(Rating(booking_id=t["booking"], ride_id=t["ride"], rater_id=rider_id, ratee_id=t["driver"]["id"], ratee_role="driver", stars=9))
        with pytest.raises(IntegrityError):
            await db.commit()
        await db.rollback()


def test_upgrade_gives_the_new_permission_to_admins_who_manage_admins(tmp_path):
    engine = create_engine(f"sqlite:///{tmp_path}/old.db")
    with engine.begin() as conn:
        conn.execute(text("CREATE TABLE rides (id INTEGER PRIMARY KEY, driver_id INTEGER, status VARCHAR(16), created_at DATETIME)"))
        conn.execute(text("CREATE TABLE bookings (id INTEGER PRIMARY KEY, ride_id INTEGER, status VARCHAR(16))"))
        conn.execute(text("CREATE TABLE users (id INTEGER PRIMARY KEY, is_admin BOOLEAN, permissions JSON)"))
        old = '["view_reports", "manage_users", "manage_admins", "manage_messages"]'
        conn.execute(text("INSERT INTO users (id, is_admin, permissions) VALUES (1, 1, :p), (2, 1, '[\"view_reports\"]'), (3, 0, '[]')"), {"p": old})
    for _ in range(2):  # twice: the second run changes nothing
        with engine.begin() as conn:
            upgrade_schema(conn)
    with engine.begin() as conn:
        rows = dict(conn.execute(text("SELECT id, permissions FROM users")).all())
    import json

    assert json.loads(rows[1]) == [
        "view_reports",
        "manage_users",
        "manage_admins",
        "manage_messages",
        "moderate_ratings",
        "manage_rides",
        "manage_finance",
        "manage_pricing",
        "manage_disputes",
    ]
    assert json.loads(rows[2]) == ["view_reports"]  # not an admin manager: unchanged
    assert json.loads(rows[3]) == []
    assert "moderate_ratings" in ALL_PERMISSIONS
