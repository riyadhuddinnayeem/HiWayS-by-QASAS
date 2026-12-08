"""Comprehensive v2.0 tests for BD-DPM pricing, Win-Win Split (all 6 invariants),
Hybrid Auth/OTP/Refresh, Mandatory Driver Verification Gate, Pickup PIN, Dual/Quorum Pool,
Max 3 Pending Bids, Co-Rider Preview, and 3-Strike 24h Cooldown."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import update

from app.config import get_settings
from app.database import SessionLocal
from app.models import Booking, DriverVerification
from app.services import fare, pricing_signals, routing
from app.services.otp import otp_send_limiter
from app.services.settlement import BookingSpan, settle_booking_win_win, win_win_contract_fare

DHAKA = (23.8103, 90.4125)
COMILLA = (23.4607, 91.1809)
FENI = (23.0159, 91.3976)
CTG = (22.3569, 91.7832)
REMOTE_UPAZILA = (24.1500, 91.6500)  # away from Tier-1 & Tier-2 hubs

_seq = 0


def _uid(prefix: str = "v2") -> str:
    global _seq
    _seq += 1
    return f"{prefix}_{_seq}"


async def _register(client, roles=("rider",), gender=None, phone=None):
    tag = _uid("u")
    payload = {
        "full_name": f"User {tag}",
        "username": tag,
        "email": f"{tag}@example.com",
        "password": "password123",
        "roles": list(roles),
    }
    if phone:
        payload["phone"] = phone
    r = await client.post("/api/auth/register", json=payload)
    assert r.status_code == 201, r.text
    data = r.json()
    headers = {"Authorization": f"Bearer {data['access_token']}"}
    if gender:
        pr = await client.patch("/api/auth/me", headers=headers, json={"gender": gender})
        assert pr.status_code == 200, pr.text
    return {"user": data["user"], "h": headers, "refresh": data["refresh_token"]}


async def _driver(client, category="sedan", seats=None, plate=None):
    u = await _register(client, roles=("driver",))
    body = {"category": category, "plate": plate or f"DH-{_uid('P').upper()}"}
    if seats is not None:
        body["seats"] = seats
    r = await client.put("/api/drivers/me/vehicle", headers=u["h"], json=body)
    assert r.status_code == 200, r.text
    return u


def _place(pt, name="Spot"):
    return {"name": name, "lat": pt[0], "lng": pt[1]}


# ---------------------------------------------------------------------------
# 1. 7-Factor BD-DPM Pricing & OSRM/Polyline Routing
# ---------------------------------------------------------------------------


async def test_bd_dpm_normal_day_and_toll_advisory(client):
    # Normal sunny Tuesday 10:00 BST (04:00 UTC), Dhaka -> Chattogram
    tuesday_bst = datetime(2026, 2, 10, 4, 0, tzinfo=timezone.utc)
    est = await fare.estimate_dynamic_fare(
        "sedan",
        DHAKA,
        CTG,
        distance_km=250.0,
        duration_min=330.0,
        pickup_time=tuesday_bst,
        weather_override=0.0,
    )
    assert est["multiplier"] == 1.0
    assert est["surge_cap"] == 1.75
    assert est["surge_cap_applied"] is False
    assert est["bid_min"] == max(est["driver_floor"], fare._round(0.85 * est["suggested_fare"]))
    assert est["bid_max"] == fare._round(1.25 * est["suggested_fare"])
    assert est["toll_advisory"] and "Meghna-Gumti" in est["toll_advisory"]


async def test_bd_dpm_normal_surge_cap_1_75x():
    # Stack storm (+0.28), gridlock (+0.25), night (+0.15), shortage (+0.20), remote drop-off (+0.14) => raw 2.02 -> cap 1.75
    night_tuesday = datetime(2026, 2, 10, 17, 30, tzinfo=timezone.utc)  # 23:30 BST
    est = await fare.estimate_dynamic_fare(
        "sedan",
        DHAKA,
        REMOTE_UPAZILA,
        distance_km=150.0,
        duration_min=400.0,  # rho > 1.80 -> gridlock +0.25
        pickup_time=night_tuesday,
        open_requests=20,
        available_drivers=1,  # shortage +0.20
        weather_override=0.28,  # storm
    )
    assert est["raw_multiplier"] > 1.75
    assert est["multiplier"] == 1.75
    assert est["surge_cap"] == 1.75
    assert est["surge_cap_applied"] is True


async def test_bd_dpm_eid_outbound_cap_2_25x_and_inbound_backhaul_discount():
    # 2026-03-21 is Eid-ul-Fitr in DEFAULT_EID_DATES; 2026-03-19 is Eid -2 (Pre-Eid peak)
    pre_eid_night = datetime(2026, 3, 19, 17, 0, tzinfo=timezone.utc)  # 23:00 BST
    outbound = await fare.estimate_dynamic_fare(
        "microbus",
        DHAKA,
        REMOTE_UPAZILA,
        distance_km=200.0,
        duration_min=450.0,  # gridlock +0.25
        pickup_time=pre_eid_night,
        open_requests=25,
        available_drivers=1,
        weather_override=0.28,
    )
    assert outbound["is_eid_peak"] is True
    assert outbound["surge_cap"] == 2.25
    assert outbound["multiplier"] == 2.25
    assert outbound["surge_cap_applied"] is True

    # Reverse direction (district inbound to Dhaka during Pre-Eid) gets -10% Backhaul Discount!
    pre_eid_day = datetime(2026, 3, 19, 4, 0, tzinfo=timezone.utc)
    inbound = await fare.estimate_dynamic_fare(
        "sedan",
        COMILLA,
        DHAKA,
        distance_km=100.0,
        duration_min=120.0,
        pickup_time=pre_eid_day,
        weather_override=0.0,
    )
    assert inbound["is_eid_peak"] is False
    assert inbound["multiplier"] == 0.9
    assert any(f["key"] == "event" and f["delta"] == -0.1 for f in inbound["factors"])


async def test_dynamic_estimate_and_rental_quote_endpoints(client):
    r = await client.post(
        "/api/fare/dynamic-estimate",
        json={"category": "sedan", "pickup": _place(DHAKA, "Dhaka"), "dropoff": _place(CTG, "Chattogram")},
    )
    assert r.status_code == 200, r.text
    data = r.json()
    assert data["suggested_fare"] >= data["driver_floor"]
    assert data["bid_min"] <= data["suggested_fare"] <= data["bid_max"]

    rq = await client.post(
        "/api/fare/rental-quote",
        json={"category": "mpv", "days": 2, "estimated_distance_km": 300, "include_fuel": True},
    )
    assert rq.status_code == 200, rq.text
    q = rq.json()
    assert q["quoted_fare"] > 0 and q["included_km_per_day"] == 200 and q["night_halt_allowance"] == 600


def test_1d_polyline_snapping_ignores_off_highway_detour():
    highway = [list(DHAKA), list(COMILLA), list(FENI), list(CTG)]
    # A point 6 km off-highway near Comilla
    off_comilla = (COMILLA[0] + 0.05, COMILLA[1] + 0.02)
    km_on, d_on = routing.project_point_on_polyline(highway, *COMILLA)
    km_off, d_off = routing.project_point_on_polyline(highway, *off_comilla)
    assert d_on < 0.1
    assert d_off > 3.0
    # Projected highway progress stays near Comilla's km, unaffected by off-highway detour
    assert abs(km_off - km_on) < 6.0


# ---------------------------------------------------------------------------
# 2. Win-Win Segment Split — All 6 Invariants
# ---------------------------------------------------------------------------


def test_win_win_invariant_1_partial_overlap_multiseat_detour_free():
    # Spec Example A: A (0..250, 1 seat, 10000), B (100..250, 2 seats, 6000)
    a = BookingSpan(1, seats=1, agreed_fare=10000, contracted_km=250.0, proj_start_km=0.0, proj_end_km=250.0)
    b = BookingSpan(2, seats=2, agreed_fare=6000, contracted_km=150.0, proj_start_km=100.0, proj_end_km=250.0)
    res_a = win_win_contract_fare(a, [a, b])
    res_b = win_win_contract_fare(b, [a, b])
    assert res_a["contract_fare"] == 6300
    assert res_b["contract_fare"] == 4600
    assert res_a["contract_fare"] + res_b["contract_fare"] == 10900  # +900 over solo!


def test_win_win_invariant_2_no_driver_revenue_drop_paradox():
    # Spec Example B: Dhaka->Sylhet 240 km, A=6000 (25/km), B=5280 (22/km)
    a = BookingSpan(1, seats=1, agreed_fare=6000, contracted_km=240.0, proj_start_km=0.0, proj_end_km=240.0)
    b = BookingSpan(2, seats=1, agreed_fare=5280, contracted_km=240.0, proj_start_km=0.0, proj_end_km=240.0)
    res_a = win_win_contract_fare(a, [a, b])
    res_b = win_win_contract_fare(b, [a, b])
    assert res_a["contract_fare"] == 3450
    assert res_b["contract_fare"] == 3450
    assert res_a["contract_fare"] + res_b["contract_fare"] == 6900  # +15% over max solo!


def test_win_win_invariant_3_three_passenger_chain_and_instant_finality():
    # Spec Example C: P1 (0..150, 4500), P2 (100..250, 4500), P3 (150..400, 7500)
    p1 = BookingSpan(1, seats=1, agreed_fare=4500, contracted_km=150.0, proj_start_km=0.0, proj_end_km=150.0)
    p2 = BookingSpan(2, seats=1, agreed_fare=4500, contracted_km=150.0, proj_start_km=100.0, proj_end_km=250.0)
    p3 = BookingSpan(3, seats=1, agreed_fare=7500, contracted_km=250.0, proj_start_km=150.0, proj_end_km=400.0)
    # Instant finality: P1's fare is identical before or after P3 boards at km 150
    r1_before_p3 = win_win_contract_fare(p1, [p1, p2])
    r1_after_p3 = win_win_contract_fare(p1, [p1, p2, p3])
    assert r1_before_p3["contract_fare"] == r1_after_p3["contract_fare"] == 3860
    r2 = win_win_contract_fare(p2, [p1, p2, p3])
    r3 = win_win_contract_fare(p3, [p1, p2, p3])
    assert r2["contract_fare"] in (2585, 2590)
    assert r3["contract_fare"] == 6225
    assert r1_after_p3["contract_fare"] + r2["contract_fare"] + r3["contract_fare"] >= 12670


def test_win_win_invariant_4_three_simultaneous_bookings_20pct_bonus():
    p1 = BookingSpan(1, seats=1, agreed_fare=5000, contracted_km=100.0, proj_start_km=0.0, proj_end_km=100.0)
    p2 = BookingSpan(2, seats=1, agreed_fare=5000, contracted_km=100.0, proj_start_km=0.0, proj_end_km=100.0)
    p3 = BookingSpan(3, seats=1, agreed_fare=5000, contracted_km=100.0, proj_start_km=0.0, proj_end_km=100.0)
    totals = [win_win_contract_fare(p, [p1, p2, p3])["contract_fare"] for p in (p1, p2, p3)]
    assert totals == [2000, 2000, 2000]  # 40% each; driver earns 6000 (1.20x)!


def test_win_win_invariant_5_passenger_cap_guarantee():
    # Even if P1 agreed 10,000 and P2 agreed 2,000, P2 NEVER pays more than 2,000
    p1 = BookingSpan(1, seats=1, agreed_fare=10000, contracted_km=100.0, proj_start_km=0.0, proj_end_km=100.0)
    p2 = BookingSpan(2, seats=1, agreed_fare=2000, contracted_km=100.0, proj_start_km=0.0, proj_end_km=100.0)
    r2 = win_win_contract_fare(p2, [p1, p2])
    assert r2["contract_fare"] <= p2.agreed_fare


def test_win_win_invariant_6_overshoot_sole_liability_and_gps_fallback():
    p1 = BookingSpan(1, seats=1, agreed_fare=6000, contracted_km=200.0, proj_start_km=0.0, proj_end_km=200.0)
    p2 = BookingSpan(2, seats=1, agreed_fare=6000, contracted_km=200.0, proj_start_km=0.0, proj_end_km=200.0)
    # GPS dropped (ridden_km=0.0): still gets projected Win-Win split!
    fallback = settle_booking_win_win(
        p1, [p1, p2], category="sedan", ridden_km=0.0, minutes_aboard=180.0, distance_from_destination_km=0.5
    )
    assert fallback["gps_fallback_used"] is True
    assert fallback["final_fare"] == 3450
    assert fallback["platform_commission"] == 345
    assert fallback["driver_net"] == 3105

    # Overshoot: billed 100% solely on top of contract_fare
    over = settle_booking_win_win(
        p1, [p1, p2], category="sedan", ridden_km=250.0, minutes_aboard=360.0, distance_from_destination_km=45.0
    )
    assert over["overshoot"] is not None and over["overshoot"]["total"] > 0
    assert over["final_fare"] == 3450 + over["overshoot"]["total"]


# ---------------------------------------------------------------------------
# 3. Hybrid Auth: Phone OTP, Refresh Token Rotation, Forgot/Reset Password
# ---------------------------------------------------------------------------


async def test_hybrid_auth_otp_refresh_and_password_reset(client):
    otp_send_limiter.reset()
    phone = "01887654321"

    # Send OTP
    s = await client.post("/api/auth/otp/send", json={"phone": phone, "purpose": "login"})
    assert s.status_code == 200, s.text
    code = s.json()["debug_code"]

    # Immediate resend hits 60s cooldown (429)
    again = await client.post("/api/auth/otp/send", json={"phone": phone, "purpose": "login"})
    assert again.status_code == 429

    # Wrong code fails
    bad = await client.post("/api/auth/otp/verify", json={"phone": phone, "code": "000000", "purpose": "login"})
    assert bad.status_code == 400

    # Correct code auto-creates phone-only user (email=None, phone_verified=True)
    ok = await client.post(
        "/api/auth/otp/verify",
        json={"phone": phone, "code": code, "purpose": "login", "full_name": "Karim Uddin"},
    )
    assert ok.status_code == 200, ok.text
    tok = ok.json()
    assert tok["user"]["email"] is None
    assert tok["user"]["phone"] == phone
    assert tok["user"]["phone_verified"] is True
    refresh1 = tok["refresh_token"]
    assert refresh1

    # Refresh token rotation
    ref = await client.post("/api/auth/refresh", json={"refresh_token": refresh1})
    assert ref.status_code == 200, ref.text
    refresh2 = ref.json()["refresh_token"]
    assert refresh2 != refresh1

    # Replaying revoked refresh1 returns 401 AND revokes the whole family (so refresh2 also fails!)
    replay = await client.post("/api/auth/refresh", json={"refresh_token": refresh1})
    assert replay.status_code == 401
    after_replay = await client.post("/api/auth/refresh", json={"refresh_token": refresh2})
    assert after_replay.status_code == 401

    # Forgot Password -> Reset Password via OTP -> Login with new password
    otp_send_limiter.reset()
    fp = await client.post("/api/auth/forgot-password", json={"phone": phone})
    assert fp.status_code == 200, fp.text
    reset_code = fp.json()["debug_code"]
    rp = await client.post(
        "/api/auth/reset-password",
        json={"phone": phone, "code": reset_code, "new_password": "newstrongpassword"},
    )
    assert rp.status_code == 204, rp.text
    lg = await client.post("/api/auth/login", json={"identifier": phone, "password": "newstrongpassword"})
    assert lg.status_code == 200, lg.text


# ---------------------------------------------------------------------------
# 4. Mandatory Driver Verification Gate & Unique NID/Licence
# ---------------------------------------------------------------------------


async def test_mandatory_driver_verification_gate_and_unique_nid(client, monkeypatch):
    rider = await _register(client)
    d1 = await _driver(client)
    d2 = await _driver(client)

    est = fare.estimate_fare("sedan", 250.0)
    req = (
        await client.post(
            "/api/requests",
            headers=rider["h"],
            json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(CTG), "offered_fare": est["total"]},
        )
    ).json()

    # Enable mandatory verification gate
    monkeypatch.setattr(get_settings(), "require_driver_verification", True)
    blocked_accept = await client.post(f"/api/requests/{req['id']}/accept", headers=d1["h"])
    assert blocked_accept.status_code == 403
    assert blocked_accept.json()["detail"] == "VERIFICATION_REQUIRED"

    blocked_bid = await client.post(
        f"/api/requests/{req['id']}/bids", headers=d1["h"], json={"amount": est["total"] + 100}
    )
    assert blocked_bid.status_code == 403
    assert blocked_bid.json()["detail"] == "VERIFICATION_REQUIRED"

    # Submit verification for d1 (with base64 doc -> stored on disk!)
    sample_png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
    lic = f"DL-V2-{_uid('L').upper()}"
    nid = f"1990{_uid('N')[-4:].replace('_', '0')}123456"
    sub = await client.put(
        "/api/drivers/me/verification",
        headers=d1["h"],
        json={
            "license_number": lic,
            "nid_number": nid,
            "license_doc_name": "lic.png",
            "license_doc_data": sample_png,
        },
    )
    assert sub.status_code == 200, sub.text
    assert sub.json()["license_doc_path"] and sub.json()["license_doc_path"].startswith("verifications/")
    assert sub.json()["has_license_doc"] is True

    # Duplicate licence or NID by d2 is rejected with 409
    dup_nid = await client.put(
        "/api/drivers/me/verification",
        headers=d2["h"],
        json={"license_number": f"DL-OTHER-{_uid('X')}", "nid_number": nid},
    )
    assert dup_nid.status_code == 409

    # Admin approves d1
    admin_login = await client.post("/api/auth/login", json={"identifier": "admin@gmail.com", "password": "test-admin-pw"})
    admin_h = {"Authorization": f"Bearer {admin_login.json()['access_token']}"}
    app_r = await client.post(
        f"/api/admin/verifications/{d1['user']['id']}/decision",
        headers=admin_h,
        json={"status": "approved"},
    )
    assert app_r.status_code == 200, app_r.text

    # Now d1 can accept!
    ok = await client.post(f"/api/requests/{req['id']}/accept", headers=d1["h"])
    assert ok.status_code == 201, ok.text


# ---------------------------------------------------------------------------
# 5. Pickup PIN, Private Full Lock, Quorum Pool, Max 3 Bids, Co-Rider Preview, 3-Strike Cooldown
# ---------------------------------------------------------------------------


async def test_pickup_pin_enforcement(client, monkeypatch):
    rider = await _register(client)
    drv = await _driver(client)
    est = fare.estimate_fare("sedan", 100.0)
    req = (
        await client.post(
            "/api/requests",
            headers=rider["h"],
            json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(COMILLA), "offered_fare": est["total"]},
        )
    ).json()
    bk = (await client.post(f"/api/requests/{req['id']}/accept", headers=drv["h"])).json()
    pin = bk["pickup_pin"]
    assert pin and len(pin) == 4 and pin.isdigit()
    assert bk["share_token"]

    monkeypatch.setattr(get_settings(), "require_pickup_pin", True)
    # Missing PIN -> 422
    r_miss = await client.post(f"/api/rides/{bk['ride_id']}/bookings/{bk['id']}/pickup", headers=drv["h"])
    assert r_miss.status_code == 422
    # Wrong PIN -> 400
    wrong_pin = "0000" if pin != "0000" else "9999"
    r_bad = await client.post(
        f"/api/rides/{bk['ride_id']}/bookings/{bk['id']}/pickup", headers=drv["h"], json={"pin": wrong_pin}
    )
    assert r_bad.status_code == 400
    # Correct PIN -> 200
    r_ok = await client.post(
        f"/api/rides/{bk['ride_id']}/bookings/{bk['id']}/pickup", headers=drv["h"], json={"pin": pin}
    )
    assert r_ok.status_code == 200
    assert r_ok.json()["pin_verified_at"] is not None


async def test_private_full_lock_and_co_rider_preview(client):
    r1 = await _register(client, gender="female")
    r2 = await _register(client, gender="female")
    drv = await _driver(client)
    est = fare.estimate_fare("sedan", 250.0)

    # Private full locks the ride
    req1 = (
        await client.post(
            "/api/requests",
            headers=r1["h"],
            json={
                "category": "sedan",
                "pickup": _place(DHAKA),
                "dropoff": _place(CTG),
                "offered_fare": est["total"],
                "trip_mode": "private_full",
            },
        )
    ).json()
    bk1 = (await client.post(f"/api/requests/{req1['id']}/accept", headers=drv["h"])).json()
    ride = (await client.get("/api/rides/active", headers=drv["h"])).json()
    assert ride["is_locked"] is True

    # Shared request cannot join a locked private ride
    req2 = (
        await client.post(
            "/api/requests",
            headers=r2["h"],
            json={"category": "sedan", "pickup": _place(COMILLA), "dropoff": _place(CTG), "offered_fare": 3500},
        )
    ).json()
    blocked = await client.post(f"/api/requests/{req2['id']}/accept", headers=drv["h"])
    assert blocked.status_code == 409

    # On a shared ride with another driver, co-rider preview shows first_name & gender (no phone/email)
    drv2 = await _driver(client)
    s1 = (
        await client.post(
            "/api/requests",
            headers=r1["h"],
            json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(CTG), "offered_fare": est["total"]},
        )
    ).json()
    await client.post(f"/api/requests/{s1['id']}/accept", headers=drv2["h"])
    bk2 = (await client.post(f"/api/requests/{req2['id']}/accept", headers=drv2["h"])).json()
    details = (await client.get(f"/api/bookings/{bk2['id']}", headers=r2["h"])).json()
    assert len(details["co_riders"]) == 1
    assert details["co_riders"][0]["gender"] == "female"
    assert "phone" not in details["co_riders"][0]


async def test_quorum_pool_for_microbus(client):
    r1, r2 = await _register(client), await _register(client)
    drv = await _driver(client, category="microbus", seats=10)  # 60% quorum = 6 seats
    est = fare.estimate_fare("microbus", 250.0)

    q1 = (
        await client.post(
            "/api/requests",
            headers=r1["h"],
            json={
                "category": "microbus",
                "seats": 2,
                "pickup": _place(DHAKA),
                "dropoff": _place(CTG),
                "offered_fare": est["total"],
                "is_quorum_pool": True,
                "seat_bid_amount": 900,
            },
        )
    ).json()
    bk1 = (await client.post(f"/api/requests/{q1['id']}/accept", headers=drv["h"])).json()
    ride = (await client.get("/api/rides/active", headers=drv["h"])).json()
    assert ride["quorum_min_seats"] == 6 and ride["quorum_met"] is False

    # Pickup blocked until quorum is met
    blocked = await client.post(f"/api/rides/{ride['id']}/bookings/{bk1['id']}/pickup", headers=drv["h"])
    assert blocked.status_code == 409

    # Second booking adds 4 seats -> 2 + 4 = 6 >= 6 -> quorum met!
    q2 = (
        await client.post(
            "/api/requests",
            headers=r2["h"],
            json={
                "category": "microbus",
                "seats": 4,
                "pickup": _place(DHAKA),
                "dropoff": _place(CTG),
                "offered_fare": est["total"],
                "is_quorum_pool": True,
                "seat_bid_amount": 900,
            },
        )
    ).json()
    await client.post(f"/api/requests/{q2['id']}/accept", headers=drv["h"])
    ride_after = (await client.get("/api/rides/active", headers=drv["h"])).json()
    assert ride_after["quorum_met"] is True
    ok = await client.post(f"/api/rides/{ride['id']}/bookings/{bk1['id']}/pickup", headers=drv["h"])
    assert ok.status_code == 200


async def test_max_3_pending_counter_bids_per_driver(client):
    drv = await _driver(client)
    est = fare.estimate_fare("sedan", 100.0)
    reqs = []
    for _ in range(4):
        rider = await _register(client)
        r = (
            await client.post(
                "/api/requests",
                headers=rider["h"],
                json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(COMILLA), "offered_fare": est["total"]},
            )
        ).json()
        reqs.append(r)

    for i in range(3):
        b = await client.post(
            f"/api/requests/{reqs[i]['id']}/bids", headers=drv["h"], json={"amount": est["total"] + 100}
        )
        assert b.status_code == 201, b.text

    fourth = await client.post(
        f"/api/requests/{reqs[3]['id']}/bids", headers=drv["h"], json={"amount": est["total"] + 100}
    )
    assert fourth.status_code == 409


async def test_grace_window_and_3_strike_24h_cooldown(client):
    rider = await _register(client)
    est = fare.estimate_fare("sedan", 100.0)

    # 3 late cancellations trigger 24-hour cooldown
    for _ in range(3):
        drv = await _driver(client)
        req = (
            await client.post(
                "/api/requests",
                headers=rider["h"],
                json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(COMILLA), "offered_fare": est["total"]},
            )
        ).json()
        bk = (await client.post(f"/api/requests/{req['id']}/accept", headers=drv["h"])).json()
        # Backdate booking.created_at beyond 5-minute grace window
        async with SessionLocal() as db:
            await db.execute(
                update(Booking)
                .where(Booking.id == bk["id"])
                .values(created_at=datetime.now(timezone.utc) - timedelta(minutes=15))
            )
            await db.commit()
        c = await client.post(f"/api/bookings/{bk['id']}/cancel", headers=rider["h"])
        assert c.status_code == 200, c.text
        assert c.json()["late_cancel"] is True

    me = (await client.get("/api/auth/me", headers=rider["h"])).json()
    assert me["consecutive_late_cancels"] == 3
    assert me["cooldown_until"] is not None
    assert me["completion_rate"] < 1.0

    # Next ride request is blocked by 24h cooldown (403)
    blocked = await client.post(
        "/api/requests",
        headers=rider["h"],
        json={"category": "sedan", "pickup": _place(DHAKA), "dropoff": _place(COMILLA), "offered_fare": est["total"]},
    )
    assert blocked.status_code == 403


async def test_online_paid_shared_ride_credits_rider_wallet_on_win_win_savings(client):
    r1 = await _register(client)
    r2 = await _register(client)
    drv = await _driver(client, category="sedan", seats=4)
    est = fare.estimate_fare("sedan", 250.0)

    # Both riders book shared Dhaka -> Chattogram; r1 pays online (bkash)
    req1 = (
        await client.post(
            "/api/requests",
            headers=r1["h"],
            json={
                "category": "sedan",
                "pickup": _place(DHAKA, "Dhaka"),
                "dropoff": _place(CTG, "Chattogram"),
                "offered_fare": est["total"],
                "payment_method": "bkash",
            },
        )
    ).json()
    assert req1["estimate"]["toll_advisory"] and "Meghna-Gumti" in req1["estimate"]["toll_advisory"]
    bk1 = (await client.post(f"/api/requests/{req1['id']}/accept", headers=drv["h"])).json()

    req2 = (
        await client.post(
            "/api/requests",
            headers=r2["h"],
            json={
                "category": "sedan",
                "pickup": _place(DHAKA, "Dhaka"),
                "dropoff": _place(CTG, "Chattogram"),
                "offered_fare": est["total"],
                "payment_method": "cash",
            },
        )
    ).json()
    bk2 = (await client.post(f"/api/requests/{req2['id']}/accept", headers=drv["h"])).json()

    # Mark r1's online booking as paid before drop-off
    async with SessionLocal() as db:
        await db.execute(update(Booking).where(Booking.id == bk1["id"]).values(payment_status="paid"))
        await db.commit()

    # Board both and drop off r1 -> Win-Win split lowers final_fare below agreed_fare -> Rider Wallet credited!
    ride_id = bk1["ride_id"]
    assert (await client.post(f"/api/rides/{ride_id}/bookings/{bk1['id']}/pickup", headers=drv["h"])).status_code == 200
    assert (await client.post(f"/api/rides/{ride_id}/bookings/{bk2['id']}/pickup", headers=drv["h"])).status_code == 200

    drop1 = await client.post(
        f"/api/rides/{ride_id}/bookings/{bk1['id']}/dropoff",
        headers=drv["h"],
        json={"lat": CTG[0], "lng": CTG[1]},
    )
    assert drop1.status_code == 200, drop1.text
    done = drop1.json()
    expected_refund = done["agreed_fare"] - done["final_fare"]
    assert expected_refund > 0
    assert done["fare_detail"]["wallet_refund"] == expected_refund

    w = await client.get("/api/wallet/rider", headers=r1["h"])
    assert w.status_code == 200, w.text
    assert w.json()["balance"] == expected_refund
