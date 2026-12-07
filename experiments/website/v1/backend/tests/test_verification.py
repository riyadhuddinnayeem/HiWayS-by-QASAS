import uuid

import pytest
from httpx import AsyncClient

from .conftest import login

SAMPLE_PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
SAMPLE_PDF = "data:application/pdf;base64,JVBERi0xLjQKJcfsj6IK"


async def _make_driver(client: AsyncClient) -> tuple[dict, int]:
    tag = uuid.uuid4().hex[:8]
    r = await client.post(
        "/api/auth/register",
        json={
            "full_name": "Verify Driver",
            "username": f"vdrv_{tag}",
            "email": f"vdrv_{tag}@example.com",
            "password": "password123",
            "roles": ["driver"],
            "driving_license": "DK-0001",
        },
    )
    assert r.status_code == 201, r.text
    data = r.json()
    headers = {"Authorization": f"Bearer {data['access_token']}"}
    v = await client.put(
        "/api/drivers/me/vehicle",
        headers=headers,
        json={"category": "sedan", "plate": f"DHAKA-{tag[:4].upper()}", "model": "Toyota Premio"},
    )
    assert v.status_code == 200, v.text
    return headers, data["user"]["id"]


@pytest.mark.asyncio
async def test_driver_verification_lifecycle_and_badge_on_bids_and_bookings(client: AsyncClient):
    drv_headers, drv_id = await _make_driver(client)
    rider_headers = await login(client, "passenger@gmail.com", "test-passenger-pw")
    admin_headers = await login(client, "admin@gmail.com", "test-admin-pw")

    # Initially no verification submission exists
    r = await client.get("/api/drivers/me/verification", headers=drv_headers)
    assert r.status_code == 200
    assert r.json() is None

    # Invalid data URL is rejected with 422
    bad = await client.put(
        "/api/drivers/me/verification",
        headers=drv_headers,
        json={"license_number": "DK-998877", "license_doc_data": "not-a-data-url"},
    )
    assert bad.status_code == 422

    # Driver submits licence + vehicle documents
    sub = await client.put(
        "/api/drivers/me/verification",
        headers=drv_headers,
        json={
            "license_number": "dk-998877-c",
            "license_expiry": "2030-12-31",
            "nid_number": "1995123456789",
            "license_doc_data": SAMPLE_PNG,
            "license_doc_name": "licence.png",
            "vehicle_doc_data": SAMPLE_PDF,
            "vehicle_doc_name": "tax_token.pdf",
        },
    )
    assert sub.status_code == 200, sub.text
    body = sub.json()
    assert body["license_number"] == "DK-998877-C"
    assert body["status"] == "pending"
    assert body["has_license_doc"] is True
    assert body["has_vehicle_doc"] is True

    # Admin stats reflect pending verification
    st = await client.get("/api/admin/stats", headers=admin_headers)
    assert st.status_code == 200
    assert st.json()["verifications_pending"] >= 1

    # Admin lists pending verifications
    lst = await client.get("/api/admin/verifications?status=pending", headers=admin_headers)
    assert lst.status_code == 200
    assert any(item["driver_id"] == drv_id for item in lst.json())

    # Admin rejects first with a note
    rej = await client.post(
        f"/api/admin/verifications/{drv_id}/decision",
        headers=admin_headers,
        json={"status": "rejected", "admin_note": "Blurry licence scan"},
    )
    assert rej.status_code == 200
    assert rej.json()["status"] == "rejected"
    assert rej.json()["admin_note"] == "Blurry licence scan"

    # Driver resubmits without re-uploading files (existing files are preserved)
    resub = await client.put(
        "/api/drivers/me/verification",
        headers=drv_headers,
        json={"license_number": "DK-998877-C", "license_expiry": "2031-06-30"},
    )
    assert resub.status_code == 200
    assert resub.json()["status"] == "pending"
    assert resub.json()["has_license_doc"] is True
    assert resub.json()["admin_note"] is None

    # Admin approves the verification
    app_res = await client.post(
        f"/api/admin/verifications/{drv_id}/decision",
        headers=admin_headers,
        json={"status": "approved", "admin_note": "BRTA licence verified"},
    )
    assert app_res.status_code == 200
    assert app_res.json()["status"] == "approved"

    # Rider posts a request, verified driver counter-bids, rider sees driver.verified == True on bid & booking
    req = await client.post(
        "/api/requests",
        headers=rider_headers,
        json={
            "category": "sedan",
            "seats": 1,
            "pickup": {"name": "Dhaka", "lat": 23.8103, "lng": 90.4125},
            "dropoff": {"name": "Cumilla", "lat": 23.4607, "lng": 91.1809},
            "offered_fare": 2500,
        },
    )
    assert req.status_code == 201, req.text
    req_id = req.json()["id"]

    bid = await client.post(
        f"/api/requests/{req_id}/bids",
        headers=drv_headers,
        json={"amount": 2700},
    )
    assert bid.status_code == 201, bid.text
    assert bid.json()["driver"]["verified"] is True
    bid_id = bid.json()["id"]

    bids_list = await client.get(f"/api/requests/{req_id}/bids", headers=rider_headers)
    assert bids_list.status_code == 200
    assert bids_list.json()[0]["driver"]["verified"] is True

    acc = await client.post(f"/api/bids/{bid_id}/accept", headers=rider_headers)
    assert acc.status_code == 200
    assert acc.json()["driver"]["verified"] is True
    bk_id = acc.json()["id"]

    # Cancel cleanup so shared rider has no leftover open bookings
    await client.post(f"/api/bookings/{bk_id}/cancel", headers=rider_headers)
