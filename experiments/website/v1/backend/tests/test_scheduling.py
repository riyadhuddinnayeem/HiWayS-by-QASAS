from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.exc import IntegrityError

from app.database import SessionLocal, upgrade_schema
from app.services import scheduling
from app.services.realtime import manager
from app.services.reminders import send_due_reminders

from .test_bidding import COMILLA, CTG, DHAKA, FENI, FakeSocket, make_request, new_driver, new_user, ping, post_request

UTC = timezone.utc
H = timedelta(hours=1)


def at(delta: timedelta) -> str:
    """An ISO pickup time `delta` from now."""
    return (datetime.now(UTC) + delta).isoformat()


# --------------------------------------------------------------------------- pure rules


def test_a_time_without_a_zone_is_bangladesh_time():
    naive = datetime(2030, 1, 1, 8, 0)
    assert scheduling.to_utc(naive) == datetime(2030, 1, 1, 2, 0, tzinfo=UTC)
    aware = datetime(2030, 1, 1, 8, 0, tzinfo=timezone(timedelta(hours=1)))
    assert scheduling.to_utc(aware) == datetime(2030, 1, 1, 7, 0, tzinfo=UTC)


def test_pickup_time_limits():
    now = datetime.now(UTC)
    scheduling.check_pickup_time(now + timedelta(minutes=11), now)
    scheduling.check_pickup_time(now + timedelta(days=13, hours=23), now)
    with pytest.raises(ValueError, match="10 minutes"):
        scheduling.check_pickup_time(now + timedelta(minutes=5), now)
    with pytest.raises(ValueError):
        scheduling.check_pickup_time(now - H, now)  # in the past
    with pytest.raises(ValueError, match="14 days"):
        scheduling.check_pickup_time(now + timedelta(days=15), now)


def test_request_expiry_follows_the_pickup_time():
    now = datetime.now(UTC)
    assert scheduling.request_expiry(None, 60, now) == now + H
    pickup = now + timedelta(days=2)
    assert scheduling.request_expiry(pickup, 60, now) == pickup + scheduling.GRACE_AFTER_PICKUP


def test_which_rides_a_request_can_join():
    now = datetime.now(UTC)
    # a ride that is moving takes as-soon-as-possible and almost-due pickups, not tomorrow's
    assert scheduling.ride_fits("in_progress", now - H, None, now)
    assert scheduling.ride_fits("in_progress", now - H, now + timedelta(minutes=20), now)
    assert not scheduling.ride_fits("in_progress", now - H, now + timedelta(hours=3), now)
    # a waiting ride takes pickups within two hours of its start
    start = now + timedelta(days=1)
    assert scheduling.ride_fits("open", start, start + timedelta(hours=1, minutes=59), now)
    assert scheduling.ride_fits("open", start, start - timedelta(hours=2), now)
    assert not scheduling.ride_fits("open", start, start + timedelta(hours=3), now)
    assert not scheduling.ride_fits("open", start, None, now)  # as soon as possible is not tomorrow
    assert scheduling.ride_fits("open", now, None, now)


def test_starting_early_is_limited():
    now = datetime.now(UTC)
    assert scheduling.can_start(now + timedelta(hours=2, minutes=59), now)
    assert not scheduling.can_start(now + timedelta(hours=3, minutes=1), now)
    assert scheduling.can_start(now - H, now)


# --------------------------------------------------------------------------- requests


async def test_scheduled_request_validation_and_expiry(client):
    rider = await new_user(client)
    soon = await post_request(client, rider, pickup_time=at(timedelta(minutes=4)))
    assert soon.status_code == 422 and "10 minutes" in soon.json()["detail"]
    far = await post_request(client, rider, pickup_time=at(timedelta(days=20)))
    assert far.status_code == 422 and "14 days" in far.json()["detail"]
    past = await post_request(client, rider, pickup_time=at(-H))
    assert past.status_code == 422

    when = datetime.now(UTC) + timedelta(hours=5)
    ok = await post_request(client, rider, pickup_time=when.isoformat())
    assert ok.status_code == 201, ok.text
    body = ok.json()
    got = datetime.fromisoformat(body["pickup_time"])
    assert abs((got - when).total_seconds()) < 1
    expires = datetime.fromisoformat(body["expires_at"])
    assert abs((expires - (when + scheduling.GRACE_AFTER_PICKUP)).total_seconds()) < 1  # open until just after the pickup time

    asap = await make_request(client, rider)
    assert asap["pickup_time"] is None


async def test_time_without_a_zone_means_bangladesh_time(client):
    rider = await new_user(client)
    local = (datetime.now(UTC) + timedelta(hours=4)).astimezone(scheduling.BDT).replace(microsecond=0, tzinfo=None)
    r = await post_request(client, rider, pickup_time=local.isoformat())
    assert r.status_code == 201, r.text
    stored = datetime.fromisoformat(r.json()["pickup_time"])
    assert stored == local.replace(tzinfo=scheduling.BDT).astimezone(UTC)


async def test_pool_sorting_and_leaving_within_filter(client):
    rider = await new_user(client)
    asap = await make_request(client, rider)  # posted first
    later = await make_request(client, rider, pickup_time=at(timedelta(days=3)))
    soon = await make_request(client, rider, pickup_time=at(timedelta(hours=3)))
    driver = await new_driver(client)

    ids = lambda rows: [r["id"] for r in rows if r["id"] in {later["id"], soon["id"], asap["id"]}]  # noqa: E731
    by_pickup = (await client.get("/api/pool?sort=pickup", headers=driver["h"])).json()
    assert ids(by_pickup) == [asap["id"], soon["id"], later["id"]]
    newest = (await client.get("/api/pool", headers=driver["h"])).json()
    assert ids(newest) == [soon["id"], later["id"], asap["id"]]  # newest posted first

    within = (await client.get("/api/pool?leaving_within_hours=4", headers=driver["h"])).json()
    assert set(ids(within)) == {asap["id"], soon["id"]}
    assert (await client.get("/api/pool?sort=cheapest", headers=driver["h"])).status_code == 422
    assert (await client.get("/api/pool?leaving_within_hours=0", headers=driver["h"])).status_code == 422


# --------------------------------------------------------------------------- rides and scheduling


async def accept(client, driver, request):
    r = await client.post(f"/api/requests/{request['id']}/accept", headers=driver["h"])
    assert r.status_code == 201, r.text
    return r.json()


async def test_a_driver_can_hold_rides_at_different_times(client):
    driver = await new_driver(client)
    r1, r2, r3 = await new_user(client), await new_user(client), await new_user(client)
    tomorrow = datetime.now(UTC) + timedelta(hours=26)

    scheduled = await accept(client, driver, await make_request(client, r1, pickup_time=tomorrow.isoformat()))
    assert scheduled["joined_ongoing"] is False
    assert scheduled["pickup_time"] is not None

    now_booking = await accept(client, driver, await make_request(client, r2, a=COMILLA, b=CTG))  # as soon as possible
    assert now_booking["ride_id"] != scheduled["ride_id"], "today's passenger must not be put on tomorrow's ride"

    same_time = await accept(client, driver, await make_request(client, r3, a=FENI, b=CTG, pickup_time=(tomorrow + H).isoformat()))
    assert same_time["joined_ongoing"] is True and same_time["ride_id"] == scheduled["ride_id"]

    rides = (await client.get("/api/rides", headers=driver["h"])).json()
    assert [r["id"] for r in rides] == [now_booking["ride_id"], scheduled["ride_id"]]  # the one for today first
    assert rides[1]["seats_taken"] == 2 and rides[1]["starts_at"] is not None
    assert (await client.get("/api/rides/active", headers=driver["h"])).json()["id"] == now_booking["ride_id"]


async def test_passenger_sees_the_pickup_time_on_the_booking(client):
    driver = await new_driver(client)
    rider = await new_user(client)
    when = datetime.now(UTC) + timedelta(hours=30)
    await accept(client, driver, await make_request(client, rider, pickup_time=when.isoformat()))
    mine = (await client.get("/api/bookings/mine", headers=rider["h"])).json()[0]
    assert abs((datetime.fromisoformat(mine["pickup_time"]) - when).total_seconds()) < 1
    assert mine["ride"]["starts_at"] is not None


async def test_a_ride_cannot_be_started_long_before_its_time_and_only_one_runs_at_once(client):
    driver = await new_driver(client)
    r1, r2, r3 = await new_user(client), await new_user(client), await new_user(client)

    far = await accept(client, driver, await make_request(client, r1, pickup_time=at(timedelta(hours=30))))
    too_early = await client.post(f"/api/rides/{far['ride_id']}/start", headers=driver["h"])
    assert too_early.status_code == 409 and "3 hours" in too_early.json()["detail"] and "Bangladesh time" in too_early.json()["detail"]
    assert (await client.post(f"/api/rides/{far['ride_id']}/bookings/{far['id']}/pickup", headers=driver["h"])).status_code == 409

    now_booking = await accept(client, driver, await make_request(client, r2, a=COMILLA, b=CTG))
    await ping(client, driver, now_booking["ride_id"], COMILLA)
    assert (await client.post(f"/api/rides/{now_booking['ride_id']}/bookings/{now_booking['id']}/pickup", headers=driver["h"])).status_code == 200

    soon = await accept(client, driver, await make_request(client, r3, a=FENI, b=CTG, pickup_time=at(timedelta(hours=5))))  # a separate ride
    assert soon["ride_id"] not in (far["ride_id"], now_booking["ride_id"])
    blocked = await client.post(f"/api/rides/{soon['ride_id']}/start", headers=driver["h"])
    assert blocked.status_code == 409  # one ride is moving, and this one is also hours away


async def test_only_one_ride_in_progress_even_when_both_are_due(client):
    driver = await new_driver(client)
    r1, r2 = await new_user(client), await new_user(client)
    first = await accept(client, driver, await make_request(client, r1, pickup_time=at(timedelta(minutes=25))))
    second = await accept(client, driver, await make_request(client, r2, a=COMILLA, b=CTG, pickup_time=at(timedelta(hours=2, minutes=50))))
    assert first["ride_id"] != second["ride_id"]  # 2.5 hours apart: more than the sharing window
    assert (await client.post(f"/api/rides/{first['ride_id']}/start", headers=driver["h"])).status_code == 200
    again = await client.post(f"/api/rides/{second['ride_id']}/start", headers=driver["h"])
    assert again.status_code == 409 and "already have a ride in progress" in again.json()["detail"]
    await client.post(f"/api/rides/{first['ride_id']}/bookings/{first['id']}/cancel", headers=driver["h"])
    assert (await client.post(f"/api/rides/{first['ride_id']}/complete", headers=driver["h"])).status_code == 200
    assert (await client.post(f"/api/rides/{second['ride_id']}/start", headers=driver["h"])).status_code == 200


async def test_a_moving_ride_takes_asap_and_nearly_due_pickups_but_not_tomorrow(client):
    driver = await new_driver(client)
    r1, r2, r3, r4 = [await new_user(client) for _ in range(4)]
    first = await accept(client, driver, await make_request(client, r1))
    await ping(client, driver, first["ride_id"], DHAKA)
    await client.post(f"/api/rides/{first['ride_id']}/bookings/{first['id']}/pickup", headers=driver["h"])

    asap = await accept(client, driver, await make_request(client, r2, a=COMILLA, b=CTG))
    assert asap["joined_ongoing"] is True and asap["ride_id"] == first["ride_id"]
    due = await accept(client, driver, await make_request(client, r3, a=FENI, b=CTG, pickup_time=at(timedelta(minutes=20))))
    assert due["ride_id"] == first["ride_id"]
    tomorrow = await accept(client, driver, await make_request(client, r4, a=COMILLA, b=CTG, pickup_time=at(timedelta(hours=26))))
    assert tomorrow["joined_ongoing"] is False and tomorrow["ride_id"] != first["ride_id"]


async def test_a_full_ride_only_blocks_requests_for_its_own_time(client):
    driver = await new_driver(client)  # sedan, 4 seats
    r1, r2, r3 = await new_user(client), await new_user(client), await new_user(client)
    tomorrow = datetime.now(UTC) + timedelta(hours=26)
    await accept(client, driver, await make_request(client, r1, seats=4, pickup_time=tomorrow.isoformat()))

    same = await make_request(client, r2, a=COMILLA, b=CTG, pickup_time=(tomorrow + H).isoformat())
    blocked = await client.post(f"/api/requests/{same['id']}/accept", headers=driver["h"])
    assert blocked.status_code == 409 and "free seats" in blocked.json()["detail"]

    other_day = await make_request(client, r3, a=COMILLA, b=CTG, pickup_time=(tomorrow + timedelta(days=2)).isoformat())
    assert (await client.post(f"/api/requests/{other_day['id']}/accept", headers=driver["h"])).status_code == 201


# --------------------------------------------------------------------------- reminders


async def test_reminders_are_sent_once_to_both_sides(client):
    driver = await new_driver(client)
    rider, later_rider = await new_user(client), await new_user(client)
    due = await accept(client, driver, await make_request(client, rider, pickup_time=at(timedelta(minutes=20))))
    not_yet = await accept(client, driver, await make_request(client, later_rider, a=COMILLA, b=CTG, pickup_time=at(timedelta(hours=30))))

    s_rider, s_driver, s_later = FakeSocket(), FakeSocket(), FakeSocket()
    manager.register(rider["id"], s_rider)
    manager.register(driver["id"], s_driver)
    manager.register(later_rider["id"], s_later)
    try:
        async with SessionLocal() as db:
            assert await send_due_reminders(db) >= 1
        mine = [e for e in s_rider.events if e["type"] == "booking.reminder"]
        assert len(mine) == 1 and mine[0]["data"]["booking_id"] == due["id"] and 15 <= mine[0]["data"]["minutes"] <= 20
        assert mine[0]["data"]["for"] == "passenger"
        theirs = [e for e in s_driver.events if e["type"] == "booking.reminder" and e["data"]["booking_id"] == due["id"]]
        assert len(theirs) == 1 and theirs[0]["data"]["for"] == "driver"
        assert not s_later.events, "a pickup that is a day away must not be reminded yet"

        async with SessionLocal() as db:  # nothing is sent twice
            await send_due_reminders(db)
        assert len([e for e in s_rider.events if e["type"] == "booking.reminder"]) == 1
        assert not_yet["id"] != due["id"]
    finally:
        for uid, s in ((rider["id"], s_rider), (driver["id"], s_driver), (later_rider["id"], s_later)):
            manager.unregister(uid, s)


async def test_no_reminder_for_cancelled_bookings(client):
    driver = await new_driver(client)
    rider = await new_user(client)
    bk = await accept(client, driver, await make_request(client, rider, pickup_time=at(timedelta(minutes=20))))
    assert (await client.post(f"/api/bookings/{bk['id']}/cancel", headers=rider["h"])).status_code == 200
    s = FakeSocket()
    manager.register(rider["id"], s)
    try:
        async with SessionLocal() as db:
            await send_due_reminders(db)
        assert not s.events
    finally:
        manager.unregister(rider["id"], s)


# --------------------------------------------------------------------------- upgrading an existing database


def old_database(tmp_path):
    """A database as the first release created it: no scheduling columns, one active ride per driver."""
    engine = create_engine(f"sqlite:///{tmp_path}/old.db")
    with engine.begin() as conn:
        conn.execute(text("CREATE TABLE rides (id INTEGER PRIMARY KEY, driver_id INTEGER, status VARCHAR(16), created_at DATETIME)"))
        conn.execute(text("CREATE TABLE bookings (id INTEGER PRIMARY KEY, ride_id INTEGER, status VARCHAR(16))"))
        conn.execute(text("CREATE UNIQUE INDEX uq_one_active_ride_per_driver ON rides (driver_id) WHERE status IN ('open', 'in_progress')"))
        conn.execute(text("INSERT INTO rides (driver_id, status, created_at) VALUES (1, 'open', '2026-11-01 08:00:00')"))
    return engine


def test_upgrade_adds_columns_backfills_and_swaps_the_index(tmp_path):
    engine = old_database(tmp_path)
    with engine.begin() as conn:
        with pytest.raises(IntegrityError):  # the old rule: a second waiting ride for driver 1 is refused
            conn.execute(text("INSERT INTO rides (driver_id, status, created_at) VALUES (1, 'open', '2026-11-02 08:00:00')"))
    with engine.begin() as conn:
        upgrade_schema(conn)
    with engine.begin() as conn:
        upgrade_schema(conn)  # running it again changes nothing

    insp = inspect(engine)
    assert "starts_at" in {c["name"] for c in insp.get_columns("rides")}
    assert {"pickup_time", "reminded_at"} <= {c["name"] for c in insp.get_columns("bookings")}
    assert {i["name"] for i in insp.get_indexes("rides")} == {"uq_one_running_ride_per_driver"}
    with engine.begin() as conn:
        assert conn.execute(text("SELECT starts_at FROM rides WHERE id = 1")).scalar() == "2026-11-01 08:00:00"  # backfilled

    with engine.begin() as conn:  # now several waiting rides are fine...
        conn.execute(text("INSERT INTO rides (driver_id, status, created_at, starts_at) VALUES (1, 'open', '2026-11-02 08:00:00', '2026-11-02 08:00:00')"))
        conn.execute(text("UPDATE rides SET status = 'in_progress' WHERE id = 1"))
    with engine.begin() as conn:  # ...but only one in progress
        with pytest.raises(IntegrityError):
            conn.execute(text("UPDATE rides SET status = 'in_progress' WHERE id = 2"))


def test_upgrade_is_a_no_op_on_a_current_database(tmp_path):
    from app.database import Base

    engine = create_engine(f"sqlite:///{tmp_path}/new.db")
    from app import models  # noqa: F401

    Base.metadata.create_all(engine)
    with engine.begin() as conn:
        upgrade_schema(conn)
        upgrade_schema(conn)
    assert {i["name"] for i in inspect(engine).get_indexes("rides")} >= {"uq_one_running_ride_per_driver"}
