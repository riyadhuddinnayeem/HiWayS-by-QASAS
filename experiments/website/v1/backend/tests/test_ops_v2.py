from datetime import datetime, timedelta, timezone
import secrets

import pytest
from sqlalchemy import select
from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.database import SessionLocal
from app.main import app
from app.models import (
    Booking,
    DriverVehicle,
    DriverVerification,
    DriverWallet,
    Notification,
    Ride,
    RideRequest,
    RiderWallet,
    Transaction,
    User,
    WsTicket,
)
from app.security import create_access_token, hash_password
from app.services.payments import sign_webhook
from app.services.realtime import manager
from tests.conftest import login


async def _create_user(
    *,
    username: str,
    full_name: str,
    phone: str | None = None,
    is_rider: bool = True,
    is_driver: bool = False,
    is_admin: bool = False,
    permissions: list[str] | None = None,
) -> User:
    async with SessionLocal() as db:
        existing = await db.scalar(select(User).where(User.username == username))
        if existing is not None:
            return existing
        u = User(
            full_name=full_name,
            username=username,
            email=f"{username}@ops-test.example.com",
            phone=phone,
            phone_verified=bool(phone),
            password_hash=hash_password("pass1234"),
            is_rider=is_rider,
            is_driver=is_driver,
            is_admin=is_admin,
            permissions=permissions or [],
        )
        db.add(u)
        await db.commit()
        await db.refresh(u)
        return u


async def _auth_headers(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(user.id)}"}


async def _setup_driver_vehicle(driver_id: int, category: str = "sedan", plate: str = "DHA-GA-11-2233", approved: bool = True):
    async with SessionLocal() as db:
        v = await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == driver_id))
        if v is None:
            v = DriverVehicle(driver_id=driver_id, category=category, plate=plate, model="Toyota Axio", seats=4)
            db.add(v)
        else:
            v.category = category
            v.plate = plate
        ver = await db.scalar(select(DriverVerification).where(DriverVerification.driver_id == driver_id))
        if ver is None:
            ver = DriverVerification(
                driver_id=driver_id,
                license_number=f"LIC-{driver_id}-{secrets.token_hex(4)}",
                nid_number=f"NID-{driver_id}-{secrets.token_hex(4)}",
                status="approved" if approved else "pending",
            )
            db.add(ver)
        else:
            ver.status = "approved" if approved else "pending"
        await db.commit()


async def _create_booking_fixture(passenger_id: int, driver_id: int, *, status: str = "confirmed") -> tuple[int, int, str]:
    now_dt = datetime.now(timezone.utc)
    share_token = f"trk_{secrets.token_urlsafe(12)}"
    async with SessionLocal() as db:
        req = RideRequest(
            passenger_id=passenger_id,
            category="sedan",
            seats=1,
            pickup_name="Dhaka",
            pickup_lat=23.8103,
            pickup_lng=90.4125,
            drop_name="Chattogram",
            drop_lat=22.3569,
            drop_lng=91.7832,
            distance_km=245.0,
            offered_fare=2500,
            suggested_fare=2500,
            route_polyline=[[23.8103, 90.4125], [22.3569, 91.7832]],
            eta_minutes=270.0,
            status="matched",
            expires_at=now_dt + timedelta(hours=1),
        )
        db.add(req)
        await db.flush()

        ride = Ride(
            driver_id=driver_id,
            category="sedan",
            seats_capacity=4,
            status="in_progress" if status in ("confirmed", "onboard") else status,
            route_polyline=[[23.8103, 90.4125], [23.0, 91.0], [22.3569, 91.7832]],
            last_lat=23.45,
            last_lng=90.85,
            last_ping_at=now_dt,
            started_at=now_dt - timedelta(minutes=30),
            completed_at=now_dt if status == "completed" else None,
        )
        db.add(ride)
        await db.flush()

        bk = Booking(
            ride_id=ride.id,
            request_id=req.id,
            passenger_id=passenger_id,
            seats=1,
            agreed_fare=2500,
            contracted_km=245.0,
            pickup_lat=23.8103,
            pickup_lng=90.4125,
            drop_lat=22.3569,
            drop_lng=91.7832,
            status=status,
            share_token=share_token,
            payment_method="online",
            payment_status="paid",
            final_fare=2000 if status == "completed" else None,
            rider_wallet_credit=500 if status == "completed" else 0,
            platform_commission=200 if status == "completed" else None,
            driver_net=1800 if status == "completed" else None,
            alight_time=now_dt if status == "completed" else None,
        )
        db.add(bk)
        await db.commit()
        return bk.id, ride.id, share_token


class _FakeSocket:
    def __init__(self):
        self.events: list[dict] = []

    async def send_json(self, payload: dict):
        self.events.append(payload)


# ---------------------------------------------------------------------------
# 1. WS Ticket Auth (30s single-use + backwards-compatible ?token=)
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_ws_ticket_auth_single_use_and_legacy_token(client):
    rider = await _create_user(username="ops_ws_rider", full_name="WS Rider", phone="+8801710000001")
    headers = await _auth_headers(rider)

    # Issue ticket
    r = await client.post("/api/ws/ticket", headers=headers)
    assert r.status_code == 200, r.text
    data = r.json()
    assert data["expires_in"] == 30
    ticket = data["ticket"]
    assert len(ticket) >= 20

    # Connect with ticket (sync Starlette TestClient exercises real WS handshake)
    with TestClient(app) as tc:
        with tc.websocket_connect(f"/ws?ticket={ticket}") as ws:
            hello = ws.receive_json()
            assert hello["type"] == "hello"
            assert hello["data"]["user_id"] == rider.id
            ws.send_text("ping")
            assert ws.receive_text() == "pong"

        # Single-use: reusing the same ticket must close with 4401
        with pytest.raises(WebSocketDisconnect) as exc:
            with tc.websocket_connect(f"/ws?ticket={ticket}") as ws:
                ws.receive_json()
        assert exc.value.code == 4401

        # Expired ticket must close with 4401
        expired_ticket = f"exp_{secrets.token_urlsafe(16)}"
        async with SessionLocal() as db:
            db.add(
                WsTicket(
                    user_id=rider.id,
                    ticket=expired_ticket,
                    expires_at=datetime.now(timezone.utc) - timedelta(seconds=5),
                )
            )
            await db.commit()
        with pytest.raises(WebSocketDisconnect) as exc2:
            with tc.websocket_connect(f"/ws?ticket={expired_ticket}") as ws:
                ws.receive_json()
        assert exc2.value.code == 4401

        # Backwards compatibility: ?token=<jwt> still works
        jwt_token = create_access_token(rider.id)
        with tc.websocket_connect(f"/ws?token={jwt_token}") as ws:
            hello2 = ws.receive_json()
            assert hello2["type"] == "hello"
            assert hello2["data"]["user_id"] == rider.id


# ---------------------------------------------------------------------------
# 2. Chat & Time-Boxed 24h Phone Reveal
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_chat_and_time_boxed_phone_reveal(client):
    passenger = await _create_user(username="ops_chat_pax", full_name="Rahim Mia", phone="01711223344", is_rider=True)
    driver = await _create_user(username="ops_chat_drv", full_name="Karim Driver", phone="01899887766", is_driver=True)
    outsider = await _create_user(username="ops_chat_out", full_name="Outsider User", phone="01900001111")
    await _setup_driver_vehicle(driver.id)

    booking_id, ride_id, _ = await _create_booking_fixture(passenger.id, driver.id, status="confirmed")
    pax_h = await _auth_headers(passenger)
    drv_h = await _auth_headers(driver)
    out_h = await _auth_headers(outsider)

    # Outsider blocked
    assert (await client.get(f"/api/bookings/{booking_id}/chat", headers=out_h)).status_code == 403
    assert (await client.post(f"/api/bookings/{booking_id}/chat", headers=out_h, json={"body": "hi"})).status_code == 403
    assert (await client.get(f"/api/bookings/{booking_id}/contact", headers=out_h)).status_code == 403

    # Register fake WS for driver to assert broadcast
    drv_ws = _FakeSocket()
    manager.register(driver.id, drv_ws)
    try:
        r_send = await client.post(
            f"/api/bookings/{booking_id}/chat",
            headers=pax_h,
            json={"body": "I am at the gate", "is_quick_reply": True},
        )
        assert r_send.status_code == 201, r_send.text
        assert r_send.json()["body"] == "I am at the gate"
        assert any(e["type"] == "chat.message" and e["data"]["body"] == "I am at the gate" for e in drv_ws.events)
    finally:
        manager.unregister(driver.id, drv_ws)

    # Driver lists chat
    r_list = await client.get(f"/api/bookings/{booking_id}/chat", headers=drv_h)
    assert r_list.status_code == 200
    assert len(r_list.json()) == 1

    # Phone revealed while confirmed
    r_contact = await client.get(f"/api/bookings/{booking_id}/contact", headers=pax_h)
    assert r_contact.status_code == 200
    assert r_contact.json()["phone_revealed"] is True
    assert r_contact.json()["phone"] == "01899887766"

    # Completed within 24h -> still revealed, chat closed (409)
    async with SessionLocal() as db:
        bk = await db.get(Booking, booking_id)
        bk.status = "completed"
        bk.alight_time = datetime.now(timezone.utc) - timedelta(hours=2)
        await db.commit()

    assert (await client.post(f"/api/bookings/{booking_id}/chat", headers=pax_h, json={"body": "late"})).status_code == 409
    r_c2 = await client.get(f"/api/bookings/{booking_id}/contact", headers=pax_h)
    assert r_c2.json()["phone_revealed"] is True
    assert r_c2.json()["reason"] == "within_24h_completion"

    # Completed > 24h ago -> phone masked
    async with SessionLocal() as db:
        bk = await db.get(Booking, booking_id)
        bk.alight_time = datetime.now(timezone.utc) - timedelta(hours=26)
        ride = await db.get(Ride, ride_id)
        ride.completed_at = datetime.now(timezone.utc) - timedelta(hours=26)
        await db.commit()

    r_c3 = await client.get(f"/api/bookings/{booking_id}/contact", headers=pax_h)
    assert r_c3.json()["phone_revealed"] is False
    assert r_c3.json()["phone"] == "018******66"
    assert r_c3.json()["reason"] == "expired_24h_window"


# ---------------------------------------------------------------------------
# 3. Safety SOS + Public Tracking Link & 2h Expiry (410 Gone)
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_sos_and_public_track_expiry(client):
    passenger = await _create_user(username="ops_sos_pax", full_name="Nadia Begum", phone="01722334455")
    driver = await _create_user(username="ops_sos_drv", full_name="Kamal Hasan", phone="01822334455", is_driver=True)
    await _setup_driver_vehicle(driver.id, plate="DHA-GA-44-5566")
    booking_id, ride_id, share_token = await _create_booking_fixture(passenger.id, driver.id, status="onboard")

    # Find seeded ops admin (admin) and register WS
    admin_headers = await login(client, "admin@gmail.com", "test-admin-pw")
    async with SessionLocal() as db:
        admin_user = await db.scalar(select(User).where(User.email == "admin@gmail.com"))

    admin_ws = _FakeSocket()
    manager.register(admin_user.id, admin_ws)
    try:
        r_sos = await client.post(
            "/api/safety/sos",
            headers=await _auth_headers(passenger),
            json={"booking_id": booking_id, "lat": 23.5, "lng": 90.9, "note": "Need urgent help"},
        )
        assert r_sos.status_code == 201, r_sos.text
        sos_id = r_sos.json()["id"]
        assert r_sos.json()["status"] == "active"
        assert any(e["type"] == "sos.alert" and e["data"]["id"] == sos_id for e in admin_ws.events)
    finally:
        manager.unregister(admin_user.id, admin_ws)

    # Admin live ops shows the open SOS and active ride; admin acknowledges & resolves
    r_live = await client.get("/api/admin/live", headers=admin_headers)
    assert r_live.status_code == 200
    assert any(s["id"] == sos_id for s in r_live.json()["open_sos"])
    assert any(r["id"] == ride_id for r in r_live.json()["active_rides"])

    r_ack = await client.post(f"/api/admin/sos/{sos_id}/status", headers=admin_headers, json={"status": "acknowledged"})
    assert r_ack.status_code == 200
    assert r_ack.json()["status"] == "acknowledged"

    r_res = await client.post(
        f"/api/admin/sos/{sos_id}/status",
        headers=admin_headers,
        json={"status": "resolved", "resolution_note": "Contacted passenger, all safe"},
    )
    assert r_res.status_code == 200
    assert r_res.json()["status"] == "resolved"

    # Public track (NO auth header!)
    r_track = await client.get(f"/api/track/{share_token}")
    assert r_track.status_code == 200, r_track.text
    t = r_track.json()
    assert t["driver_first_name"] == "Kamal"
    assert t["vehicle"]["plate"] == "DHA-GA-44-5566"
    assert t["vehicle"]["model"] == "Toyota Axio"
    assert t["location"]["lat"] == 23.45
    assert t["eta_minutes"] == 270.0
    assert len(t["route_polyline"]) == 3

    # Ride completed > 2 hours ago -> 410 Gone
    async with SessionLocal() as db:
        ride = await db.get(Ride, ride_id)
        ride.status = "completed"
        ride.completed_at = datetime.now(timezone.utc) - timedelta(hours=3)
        await db.commit()

    r_expired = await client.get(f"/api/track/{share_token}")
    assert r_expired.status_code == 410


# ---------------------------------------------------------------------------
# 4. Hybrid Rent-a-Car (Quote, Open Pool, Atomic Claim, Status, Admin Assign)
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_rentals_quote_atomic_claim_and_admin_assign(client):
    rider = await _create_user(username="ops_rent_rider", full_name="Rental Rider")
    drv1 = await _create_user(username="ops_rent_drv1", full_name="Driver One", is_driver=True)
    drv2 = await _create_user(username="ops_rent_drv2", full_name="Driver Two", is_driver=True)
    drv_suv = await _create_user(username="ops_rent_suv", full_name="SUV Driver", is_driver=True)

    await _setup_driver_vehicle(drv1.id, category="sedan", plate="DHA-GA-10-1001")
    await _setup_driver_vehicle(drv2.id, category="sedan", plate="DHA-GA-10-1002")
    await _setup_driver_vehicle(drv_suv.id, category="suv", plate="DHA-GHA-99-9999")

    rider_h = await _auth_headers(rider)
    drv1_h = await _auth_headers(drv1)
    drv2_h = await _auth_headers(drv2)
    suv_h = await _auth_headers(drv_suv)

    # Create rental with explicit 10h / 200km/day terms
    r_create = await client.post(
        "/api/rentals",
        headers=rider_h,
        json={
            "category": "sedan",
            "pickup_name": "Gulshan 2, Dhaka",
            "pickup_lat": 23.7925,
            "pickup_lng": 90.4078,
            "dest_name": "Sylhet",
            "dest_lat": 24.8949,
            "dest_lng": 91.8687,
            "start_date": (datetime.now(timezone.utc) + timedelta(days=2)).isoformat(),
            "days": 2,
            "fuel_included": False,
            "payment_method": "online",
        },
    )
    assert r_create.status_code == 201, r_create.text
    rental = r_create.json()
    rental_id = rental["id"]
    assert rental["quoted_fare"] > 0
    assert rental["terms"]["included_hours_per_day"] == 10
    assert rental["terms"]["included_km_per_day"] == 200
    assert rental["terms"]["extra_km_rate"] > 0
    assert rental["terms"]["overtime_hour_rate"] >= 200
    assert rental["terms"]["night_halt_allowance"] >= 500

    # Rider sees it in /mine
    assert any(x["id"] == rental_id for x in (await client.get("/api/rentals/mine", headers=rider_h)).json())

    # Sedan driver sees it in /open; SUV driver does not
    assert any(x["id"] == rental_id for x in (await client.get("/api/rentals/open", headers=drv1_h)).json())
    assert all(x["id"] != rental_id for x in (await client.get("/api/rentals/open", headers=suv_h)).json())

    # SUV driver cannot claim sedan rental
    assert (await client.post(f"/api/rentals/{rental_id}/claim", headers=suv_h)).status_code == 409

    # Driver 1 claims atomically; Driver 2 gets 409 Conflict
    r_claim1 = await client.post(f"/api/rentals/{rental_id}/claim", headers=drv1_h)
    assert r_claim1.status_code == 200, r_claim1.text
    assert r_claim1.json()["status"] == "confirmed"
    assert r_claim1.json()["driver_id"] == drv1.id

    r_claim2 = await client.post(f"/api/rentals/{rental_id}/claim", headers=drv2_h)
    assert r_claim2.status_code == 409

    # Status lifecycle: confirmed -> active -> completed
    r_act = await client.post(f"/api/rentals/{rental_id}/status", headers=drv1_h, json={"status": "active"})
    assert r_act.status_code == 200 and r_act.json()["status"] == "active"

    r_done = await client.post(f"/api/rentals/{rental_id}/status", headers=drv1_h, json={"status": "completed"})
    assert r_done.status_code == 200 and r_done.json()["status"] == "completed"
    assert r_done.json()["completed_at"] is not None

    # Create second rental and test Admin list + Admin assign
    r_create2 = await client.post(
        "/api/rentals",
        headers=rider_h,
        json={
            "category": "sedan",
            "pickup_lat": 23.8,
            "pickup_lng": 90.4,
            "start_date": (datetime.now(timezone.utc) + timedelta(days=3)).isoformat(),
            "days": 1,
        },
    )
    rental2_id = r_create2.json()["id"]
    admin_h = await login(client, "admin@gmail.com", "test-admin-pw")
    r_admin_list = await client.get("/api/admin/rentals?status=pending", headers=admin_h)
    assert r_admin_list.status_code == 200
    assert any(x["id"] == rental2_id for x in r_admin_list.json())

    r_assign = await client.post(f"/api/admin/rentals/{rental2_id}/assign", headers=admin_h, json={"driver_id": drv2.id})
    assert r_assign.status_code == 200
    assert r_assign.json()["status"] == "assigned"
    assert r_assign.json()["driver_id"] == drv2.id


# ---------------------------------------------------------------------------
# 5. Payments, Rider/Driver Wallets, -1500 Credit Limit, Idempotent Webhook & Receipt
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_payments_wallets_credit_limit_webhook_and_receipt(client):
    rider = await _create_user(username="ops_pay_rider", full_name="Pay Rider")
    driver = await _create_user(username="ops_pay_drv", full_name="Pay Driver", is_driver=True)
    await _setup_driver_vehicle(driver.id)
    booking_id, _, _ = await _create_booking_fixture(rider.id, driver.id, status="completed")

    rider_h = await _auth_headers(rider)
    drv_h = await _auth_headers(driver)
    admin_h = await login(client, "admin@gmail.com", "test-admin-pw")

    # Seed driver wallet at -1500 (at credit limit -> blocked for cash) & rider wallet with 500 BDT shared savings
    async with SessionLocal() as db:
        db.add(DriverWallet(driver_id=driver.id, balance=-1500, credit_limit=-1500, total_earned=15000))
        db.add(RiderWallet(rider_id=rider.id, balance=500))
        db.add(
            Transaction(
                idempotency_key=f"split_ref_{booking_id}",
                user_id=rider.id,
                booking_id=booking_id,
                wallet_type="rider",
                tx_type="rider_split_refund",
                amount=500,
                balance_after=500,
                gateway="internal",
                status="completed",
            )
        )
        await db.commit()

    # Driver wallet shows -1500 credit limit breached
    r_dw = await client.get("/api/wallet/driver", headers=drv_h)
    assert r_dw.status_code == 200
    assert r_dw.json()["balance"] == -1500
    assert r_dw.json()["credit_limit"] == -1500
    assert r_dw.json()["is_blocked_for_cash"] is True
    assert r_dw.json()["available_credit"] == 0

    # Driver initiates online commission top-up (pending) and confirms via idempotent webhook
    idem_key = f"wh_topup_{secrets.token_hex(8)}"
    r_topup = await client.post(
        "/api/wallet/driver/topup",
        headers=drv_h,
        json={"amount": 2000, "gateway": "bkash", "idempotency_key": idem_key},
    )
    assert r_topup.status_code == 201, r_topup.text
    assert r_topup.json()["transaction"]["status"] == "pending"

    # Webhook with bad signature -> 401
    wh_payload = {
        "idempotency_key": idem_key,
        "gateway": "bkash",
        "gateway_ref": "bkash_tx_999",
        "user_id": driver.id,
        "wallet_type": "driver",
        "tx_type": "wallet_topup",
        "amount": 2000,
        "status": "completed",
    }
    assert (await client.post("/api/payments/webhook", json=wh_payload, headers={"X-Webhook-Signature": "bad"})).status_code == 401

    # Valid signature -> credits +2000 (balance becomes +500, unblocked!)
    valid_sig = sign_webhook(idem_key, 2000, "completed")
    r_wh1 = await client.post("/api/payments/webhook", json=wh_payload, headers={"X-Webhook-Signature": valid_sig})
    assert r_wh1.status_code == 200, r_wh1.text
    assert r_wh1.json()["idempotent_replay"] is False
    assert r_wh1.json()["transaction"]["balance_after"] == 500

    # Replay same webhook -> idempotent, NO double-credit!
    r_wh2 = await client.post("/api/payments/webhook", json=wh_payload, headers={"X-Webhook-Signature": valid_sig})
    assert r_wh2.status_code == 200
    assert r_wh2.json()["idempotent_replay"] is True

    r_dw2 = await client.get("/api/wallet/driver", headers=drv_h)
    assert r_dw2.json()["balance"] == 500
    assert r_dw2.json()["is_blocked_for_cash"] is False
    assert r_dw2.json()["available_credit"] == 2000

    # Driver requests payout of 300 -> balance becomes 200; Admin approves
    r_po = await client.post(
        "/api/wallet/driver/payout",
        headers=drv_h,
        json={"amount": 300, "gateway": "bkash", "account_number": "01711112222"},
    )
    assert r_po.status_code == 201, r_po.text
    payout_tx_id = r_po.json()["transaction"]["id"]
    assert r_po.json()["wallet"]["balance"] == 200

    r_fin = await client.get("/api/admin/finance", headers=admin_h)
    assert r_fin.status_code == 200
    assert any(p["id"] == payout_tx_id for p in r_fin.json()["pending_payouts"])

    r_app = await client.post(
        f"/api/admin/finance/payouts/{payout_tx_id}/approve",
        headers=admin_h,
        json={"action": "approve", "gateway_ref": "bkash_out_1"},
    )
    assert r_app.status_code == 200
    assert r_app.json()["status"] == "completed"
    assert r_app.json()["tx_type"] == "payout_completed"

    # Rider wallet shows 500 BDT shared savings; rider withdraws 400; admin rejects -> refunded back to 500
    r_rw = await client.get("/api/wallet/rider", headers=rider_h)
    assert r_rw.status_code == 200
    assert r_rw.json()["balance"] == 500
    assert r_rw.json()["shared_savings_total"] == 500

    r_wd = await client.post(
        "/api/wallet/rider/withdraw",
        headers=rider_h,
        json={"amount": 400, "gateway": "bkash", "account_number": "01811112222"},
    )
    assert r_wd.status_code == 201
    wd_tx_id = r_wd.json()["transaction"]["id"]
    assert r_wd.json()["balance"] == 100

    r_rej = await client.post(
        f"/api/admin/finance/payouts/{wd_tx_id}/approve",
        headers=admin_h,
        json={"action": "reject", "note": "Invalid bKash account"},
    )
    assert r_rej.status_code == 200
    assert r_rej.json()["status"] == "rejected"
    assert (await client.get("/api/wallet/rider", headers=rider_h)).json()["balance"] == 500

    # Transactions list & digital receipt
    r_txs = await client.get("/api/payments/transactions", headers=rider_h)
    assert r_txs.status_code == 200 and len(r_txs.json()) >= 2

    r_rcpt = await client.get(f"/api/bookings/{booking_id}/receipt", headers=rider_h)
    assert r_rcpt.status_code == 200, r_rcpt.text
    rcpt = r_rcpt.json()
    assert rcpt["receipt_number"] == f"HWS-{booking_id:06d}"
    assert rcpt["agreed_fare"] == 2500
    assert rcpt["final_fare"] == 2000
    assert rcpt["rider_wallet_credit"] == 500


# ---------------------------------------------------------------------------
# 6. Saved Places, Notifications, Disputes & Admin Pricing/Disputes + RBAC
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_saved_places_notifications_disputes_and_admin_ops(client):
    rider = await _create_user(username="ops_misc_rider", full_name="Misc Rider")
    driver = await _create_user(username="ops_misc_drv", full_name="Misc Driver", is_driver=True)
    limited_admin = await _create_user(
        username="ops_limited_admin",
        full_name="Limited Admin",
        is_rider=False,
        is_admin=True,
        permissions=["view_reports"],
    )
    rider_h = await _auth_headers(rider)
    drv_h = await _auth_headers(driver)
    lim_h = await _auth_headers(limited_admin)
    admin_h = await login(client, "admin@gmail.com", "test-admin-pw")

    # Saved places CRUD + isolation
    r_sp = await client.post(
        "/api/places/saved",
        headers=rider_h,
        json={"label": "Home", "name": "Dhanmondi 27, Dhaka", "lat": 23.7511, "lng": 90.3733},
    )
    assert r_sp.status_code == 201
    place_id = r_sp.json()["id"]
    assert len((await client.get("/api/places/saved", headers=rider_h)).json()) == 1
    assert (await client.delete(f"/api/places/saved/{place_id}", headers=drv_h)).status_code == 404
    assert (await client.delete(f"/api/places/saved/{place_id}", headers=rider_h)).status_code == 204
    assert len((await client.get("/api/places/saved", headers=rider_h)).json()) == 0

    # Notifications
    async with SessionLocal() as db:
        n1 = Notification(user_id=rider.id, kind="info", title="Welcome", body="Hello HiWayS")
        n2 = Notification(user_id=rider.id, kind="promo", title="Discount", body="10% backhaul")
        db.add_all([n1, n2])
        await db.commit()
        await db.refresh(n1)
        n1_id = n1.id

    r_notifs = await client.get("/api/notifications", headers=rider_h)
    assert r_notifs.status_code == 200 and len(r_notifs.json()) == 2
    r_read1 = await client.post(f"/api/notifications/{n1_id}/read", headers=rider_h)
    assert r_read1.status_code == 200 and r_read1.json()["is_read"] is True
    r_read_all = await client.post("/api/notifications/read-all", headers=rider_h)
    assert r_read_all.status_code == 200 and r_read_all.json()["updated"] == 1
    assert len((await client.get("/api/notifications?unread_only=true", headers=rider_h)).json()) == 0

    # Disputes + Admin resolution
    booking_id, _, _ = await _create_booking_fixture(rider.id, driver.id, status="completed")
    r_disp = await client.post(
        "/api/disputes",
        headers=rider_h,
        json={"booking_id": booking_id, "category": "fare", "description": "Driver asked extra cash at toll"},
    )
    assert r_disp.status_code == 201, r_disp.text
    disp_id = r_disp.json()["id"]
    assert r_disp.json()["against_user_id"] == driver.id
    assert any(d["id"] == disp_id for d in (await client.get("/api/disputes/mine", headers=rider_h)).json())

    # Restricted admin blocked on all v2 admin ops endpoints
    assert (await client.get("/api/admin/live", headers=lim_h)).status_code == 403
    assert (await client.get("/api/admin/rentals", headers=lim_h)).status_code == 403
    assert (await client.get("/api/admin/pricing/config", headers=lim_h)).status_code == 403
    assert (await client.get("/api/admin/finance", headers=lim_h)).status_code == 403
    assert (await client.get("/api/admin/disputes", headers=lim_h)).status_code == 403

    # Admin resolves dispute
    assert any(d["id"] == disp_id for d in (await client.get("/api/admin/disputes?status=open", headers=admin_h)).json())
    r_res = await client.post(
        f"/api/admin/disputes/{disp_id}/resolve",
        headers=admin_h,
        json={"status": "resolved", "resolution_note": "Verified toll receipt; credited 100 BDT"},
    )
    assert r_res.status_code == 200
    assert r_res.json()["status"] == "resolved"

    # Admin pricing config & overrides
    r_pc = await client.get("/api/admin/pricing/config", headers=admin_h)
    assert r_pc.status_code == 200 and len(r_pc.json()) >= 6

    r_upd = await client.put(
        "/api/admin/pricing/config",
        headers=admin_h,
        json={"category": "sedan", "commission_pct": 12.0, "surge_cap_eid": 2.25},
    )
    assert r_upd.status_code == 200
    assert r_upd.json()["commission_pct"] == 12.0

    r_ov = await client.post(
        "/api/admin/pricing/overrides",
        headers=admin_h,
        json={"name": "Eid-ul-Fitr Peak", "scope": "eid_date", "delta": 0.35},
    )
    assert r_ov.status_code == 201
    ov_id = r_ov.json()["id"]
    assert any(o["id"] == ov_id for o in (await client.get("/api/admin/pricing/overrides", headers=admin_h)).json())
    assert (await client.delete(f"/api/admin/pricing/overrides/{ov_id}", headers=admin_h)).status_code == 204


# ---------------------------------------------------------------------------
# 7. OWASP Security Regressions (Sandbox Gate, Idempotency IDOR, Ownership, SOS Ride IDOR)
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_security_regressions_payments_and_sos(client, monkeypatch):
    rider1 = await _create_user(username="ops_sec_r1", full_name="Sec Rider One")
    rider2 = await _create_user(username="ops_sec_r2", full_name="Sec Rider Two")
    drv1 = await _create_user(username="ops_sec_d1", full_name="Sec Driver One", is_driver=True)
    drv2 = await _create_user(username="ops_sec_d2", full_name="Sec Driver Two", is_driver=True)
    await _setup_driver_vehicle(drv1.id)
    await _setup_driver_vehicle(drv2.id)

    r1_h = await _auth_headers(rider1)
    r2_h = await _auth_headers(rider2)
    d1_h = await _auth_headers(drv1)
    d2_h = await _auth_headers(drv2)

    # 1. auto_confirm_sandbox blocked with 403 when PAYMENT_GATEWAY=sslcommerz
    monkeypatch.setenv("PAYMENT_GATEWAY", "sslcommerz")
    r_blocked = await client.post(
        "/api/wallet/driver/topup",
        headers=d1_h,
        json={"amount": 500, "gateway": "bkash", "auto_confirm_sandbox": True},
    )
    assert r_blocked.status_code == 403
    monkeypatch.setenv("PAYMENT_GATEWAY", "sandbox")

    # 2. Cross-user idempotency_key replay -> 409 Conflict (no cross-user data leak)
    shared_key_init = f"sec_init_{secrets.token_hex(6)}"
    assert (
        await client.post(
            "/api/payments/initiate",
            headers=r1_h,
            json={"gateway": "bkash", "amount": 100, "idempotency_key": shared_key_init},
        )
    ).status_code == 201
    assert (
        await client.post(
            "/api/payments/initiate",
            headers=r2_h,
            json={"gateway": "bkash", "amount": 100, "idempotency_key": shared_key_init},
        )
    ).status_code == 409

    shared_key_topup = f"sec_topup_{secrets.token_hex(6)}"
    assert (
        await client.post(
            "/api/wallet/driver/topup",
            headers=d1_h,
            json={"amount": 500, "gateway": "bkash", "idempotency_key": shared_key_topup, "auto_confirm_sandbox": True},
        )
    ).status_code == 201
    assert (
        await client.post(
            "/api/wallet/driver/topup",
            headers=d2_h,
            json={"amount": 500, "gateway": "bkash", "idempotency_key": shared_key_topup},
        )
    ).status_code == 409

    shared_key_payout = f"sec_payout_{secrets.token_hex(6)}"
    assert (
        await client.post(
            "/api/wallet/driver/payout",
            headers=d1_h,
            json={"amount": 100, "gateway": "bkash", "account_number": "01799998888", "idempotency_key": shared_key_payout},
        )
    ).status_code == 201
    assert (
        await client.post(
            "/api/wallet/driver/payout",
            headers=d2_h,
            json={"amount": 100, "gateway": "bkash", "account_number": "01700001111", "idempotency_key": shared_key_payout},
        )
    ).status_code == 409

    async with SessionLocal() as db:
        db.add(RiderWallet(rider_id=rider1.id, balance=500))
        await db.commit()
    shared_key_wd = f"sec_wd_{secrets.token_hex(6)}"
    assert (
        await client.post(
            "/api/wallet/rider/withdraw",
            headers=r1_h,
            json={"amount": 100, "gateway": "bkash", "account_number": "01899998888", "idempotency_key": shared_key_wd},
        )
    ).status_code == 201
    assert (
        await client.post(
            "/api/wallet/rider/withdraw",
            headers=r2_h,
            json={"amount": 100, "gateway": "bkash", "account_number": "01800001111", "idempotency_key": shared_key_wd},
        )
    ).status_code == 409

    # 3. initiate_online_payment verifies booking_id & rental_id ownership
    booking_id, ride_id, _ = await _create_booking_fixture(rider1.id, drv1.id, status="confirmed")
    r_rent = await client.post(
        "/api/rentals",
        headers=r1_h,
        json={
            "category": "sedan",
            "pickup_lat": 23.8,
            "pickup_lng": 90.4,
            "start_date": (datetime.now(timezone.utc) + timedelta(days=1)).isoformat(),
            "days": 1,
        },
    )
    rental_id = r_rent.json()["id"]

    assert (
        await client.post(
            "/api/payments/initiate",
            headers=r2_h,
            json={"gateway": "bkash", "amount": 500, "booking_id": booking_id, "purpose": "booking_payment"},
        )
    ).status_code == 403
    assert (
        await client.post(
            "/api/payments/initiate",
            headers=r2_h,
            json={"gateway": "bkash", "amount": 500, "rental_id": rental_id, "purpose": "rental_payment"},
        )
    ).status_code == 403
    assert (
        await client.post(
            "/api/payments/initiate",
            headers=r1_h,
            json={"gateway": "bkash", "amount": 500, "booking_id": 999999, "purpose": "booking_payment"},
        )
    ).status_code == 404

    # 4. SOS Ride IDOR: outsider on ride_id -> 403; mismatched (booking_id, ride_id) -> 400
    assert (
        await client.post("/api/safety/sos", headers=r2_h, json={"ride_id": ride_id, "note": "Spoofed SOS"})
    ).status_code == 403
    assert (
        await client.post(
            "/api/safety/sos",
            headers=r1_h,
            json={"booking_id": booking_id, "ride_id": ride_id + 999, "note": "Mismatched ride"},
        )
    ).status_code == 400
    # Legitimate driver on ride_id without booking_id -> 201
    assert (
        await client.post("/api/safety/sos", headers=d1_h, json={"ride_id": ride_id, "note": "Driver emergency"})
    ).status_code == 201
