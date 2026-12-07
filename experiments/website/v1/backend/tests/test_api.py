from .conftest import login


async def test_seeded_admin_can_login_and_sees_stats(client):
    h = await login(client, "admin@gmail.com", "test-admin-pw")
    me = (await client.get("/api/auth/me", headers=h)).json()
    assert me["is_admin"] and me["full_name"] == "Demo Admin"
    stats = (await client.get("/api/admin/stats", headers=h)).json()
    assert stats["admins"] >= 1 and len(stats["signups_last_7_days"]) == 7


async def test_all_seed_accounts_work_and_passwords_are_hashed(client):
    for user, pw in [("admin@gmail.com", "test-admin-pw"), ("passenger@gmail.com", "test-passenger-pw")]:
        await login(client, user, pw)
    from sqlalchemy import select

    from app.database import SessionLocal
    from app.models import User

    async with SessionLocal() as db:
        hashes = (await db.scalars(select(User.password_hash))).all()
    assert hashes and all(h.startswith("$2") for h in hashes)


async def test_wrong_password_rejected(client):
    r = await client.post("/api/auth/login", json={"identifier": "admin@gmail.com", "password": "nope"})
    assert r.status_code == 401


async def test_register_roles_and_duplicates(client):
    body = {
        "full_name": "Test Driver",
        "username": "TestDriver",
        "email": "driver@x.com",
        "password": "secret1",
        "roles": ["rider", "driver"],
    }
    r = await client.post("/api/auth/register", json=body)
    assert r.status_code == 201, r.text
    user = r.json()["user"]
    assert user["username"] == "testdriver" and user["is_rider"] and user["is_driver"]
    assert user["driving_license"] is None  # optional for now
    assert (await client.post("/api/auth/register", json=body)).status_code == 409
    bad = dict(body, username="x", roles=[])
    assert (await client.post("/api/auth/register", json=bad)).status_code == 422


async def test_user_can_switch_roles_but_not_remove_all(client):
    h = await login(client, "passenger@gmail.com", "test-passenger-pw")
    r = await client.patch("/api/auth/me", headers=h, json={"is_driver": True, "driving_license": "DL-123"})
    assert r.status_code == 200 and r.json()["is_driver"] and r.json()["driving_license"] == "DL-123"
    r = await client.patch("/api/auth/me", headers=h, json={"is_rider": False, "is_driver": False})
    assert r.status_code == 422


async def test_normal_user_cannot_use_admin_api(client):
    h = await login(client, "passenger@gmail.com", "test-passenger-pw")
    assert (await client.get("/api/admin/users", headers=h)).status_code == 403
    assert (await client.get("/api/admin/stats")).status_code == 401


async def test_admin_creates_admin_with_limited_permissions(client):
    h = await login(client, "admin@gmail.com", "test-admin-pw")
    r = await client.post(
        "/api/admin/admins",
        headers=h,
        json={"full_name": "Limited Admin", "username": "limited", "email": "lim@x.com", "password": "limited1", "permissions": ["view_reports"]},
    )
    assert r.status_code == 201, r.text
    lim = await login(client, "limited", "limited1")
    assert (await client.get("/api/admin/stats", headers=lim)).status_code == 200
    assert (await client.get("/api/admin/users", headers=lim)).status_code == 403
    assert (await client.post("/api/admin/admins", headers=lim, json={})).status_code in (403, 422)
    bad = await client.post(
        "/api/admin/admins",
        headers=h,
        json={"full_name": "Bad Perm", "username": "badperm", "email": "bp@x.com", "password": "badperm1", "permissions": ["fly"]},
    )
    assert bad.status_code == 422


async def test_admin_cannot_lock_everyone_out(client):
    h = await login(client, "admin@gmail.com", "test-admin-pw")
    me = (await client.get("/api/auth/me", headers=h)).json()
    r = await client.put(f"/api/admin/users/{me['id']}/admin", headers=h, json={"is_admin": False, "permissions": []})
    assert r.status_code == 400
    r = await client.patch(f"/api/admin/users/{me['id']}", headers=h, json={"is_active": False})
    assert r.status_code == 400


async def test_admin_deactivates_user_who_then_cannot_login(client):
    h = await login(client, "admin@gmail.com", "test-admin-pw")
    users = (await client.get("/api/admin/users?q=passenger@gmail.com", headers=h)).json()
    rid = users[0]["id"]
    assert (await client.patch(f"/api/admin/users/{rid}", headers=h, json={"is_active": False})).status_code == 200
    r = await client.post("/api/auth/login", json={"identifier": "passenger@gmail.com", "password": "test-passenger-pw"})
    assert r.status_code == 403
    await client.patch(f"/api/admin/users/{rid}", headers=h, json={"is_active": True})
    await login(client, "passenger@gmail.com", "test-passenger-pw")


async def test_contact_message_flow(client):
    r = await client.post("/api/contact", json={"name": "Visitor", "email": "v@x.com", "message": "Hello HiWayS team"})
    assert r.status_code == 201
    h = await login(client, "admin@gmail.com", "test-admin-pw")
    msgs = (await client.get("/api/admin/messages", headers=h)).json()
    assert any(m["name"] == "Visitor" for m in msgs)
    mid = msgs[0]["id"]
    r = await client.patch(f"/api/admin/messages/{mid}", headers=h, json={"is_read": True})
    assert r.json()["is_read"] is True


async def test_public_fare_endpoints(client):
    cats = (await client.get("/api/fare/categories")).json()
    assert len(cats) == 6
    r = await client.post("/api/fare/estimate", json={"category": "microbus", "distance_km": 150})
    assert r.status_code == 200 and r.json()["total"] > 0
    assert (await client.post("/api/fare/estimate", json={"category": "nope", "distance_km": 5})).status_code == 422
