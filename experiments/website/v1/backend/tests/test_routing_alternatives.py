"""Tests for Bangladesh multi-route OSRM preview, BD bounds validation, and driver route-switch."""

from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.services import routing


def _mock_osrm_response():
    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "code": "Ok",
        "routes": [
            {
                "distance": 248000.0,
                "duration": 16200.0,  # 270 min
                "legs": [{"summary": "N1, Dhaka-Chattogram Hwy"}],
                "geometry": {
                    "type": "LineString",
                    "coordinates": [
                        [90.4125, 23.8103],
                        [90.6140, 23.5950],  # Meghna-Gumti Bridge
                        [91.1809, 23.4607],
                        [91.7832, 22.3569],
                    ],
                },
            },
            {
                "distance": 268000.0,
                "duration": 18000.0,  # 300 min
                "legs": [{"summary": "R140, Chandpur Bypass"}],
                "geometry": {
                    "type": "LineString",
                    "coordinates": [
                        [90.4125, 23.8103],
                        [90.8500, 23.2300],
                        [91.7832, 22.3569],
                    ],
                },
            },
        ],
    }
    return mock_resp


@pytest.mark.asyncio
async def test_routes_preview_returns_sorted_alternatives(client):
    mock_client = AsyncMock()
    mock_client.get = AsyncMock(return_value=_mock_osrm_response())
    mock_client.__aenter__ = AsyncMock(return_value=mock_client)
    mock_client.__aexit__ = AsyncMock(return_value=False)

    mock_settings = MagicMock()
    mock_settings.osrm_enabled = True
    mock_settings.osrm_url = "http://localhost:5000"
    mock_settings.osrm_timeout = 4.0

    with (
        patch("app.services.routing.get_settings", return_value=mock_settings),
        patch("app.services.routing.httpx.AsyncClient", return_value=mock_client),
        patch("app.services.routing.compute_bd_eta_multiplier", new=AsyncMock(return_value=1.15)),
    ):
        resp = await client.post(
            "/api/routes/preview",
            json={
                "pickup": {"lat": 23.8103, "lng": 90.4125},
                "dropoff": {"lat": 22.3569, "lng": 91.7832},
                "alternatives": 3,
            },
        )
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["source"] == "osrm"
    assert len(data["routes"]) == 2
    r0, r1 = data["routes"][0], data["routes"][1]
    assert r0["is_fastest"] is True
    assert r1["is_fastest"] is False
    assert r0["duration_min"] < r1["duration_min"]
    assert "Meghna-Gumti Bridge" in (r0["toll_advisory"] or "")
    assert r0["summary"] == "N1, Dhaka-Chattogram Hwy"
    assert len(r0["polyline"]) == 4


@pytest.mark.asyncio
async def test_routes_preview_rejects_outside_bangladesh(client):
    resp = await client.post(
        "/api/routes/preview",
        json={
            "pickup": {"lat": 28.6139, "lng": 77.2090},  # New Delhi (outside BD)
            "dropoff": {"lat": 23.8103, "lng": 90.4125},
        },
    )
    assert resp.status_code == 422
    assert "Bangladesh" in resp.text


@pytest.mark.asyncio
async def test_routes_preview_fallback_when_osrm_offline(client):
    mock_client = AsyncMock()
    mock_client.get = AsyncMock(side_effect=RuntimeError("connection refused"))
    mock_client.__aenter__ = AsyncMock(return_value=mock_client)
    mock_client.__aexit__ = AsyncMock(return_value=False)

    with (
        patch("app.services.routing.httpx.AsyncClient", return_value=mock_client),
        patch("app.services.routing.compute_bd_eta_multiplier", new=AsyncMock(return_value=1.0)),
    ):
        resp = await client.post(
            "/api/routes/preview",
            json={
                "pickup": {"lat": 23.8103, "lng": 90.4125},
                "dropoff": {"lat": 24.8949, "lng": 91.8687},
            },
        )
    assert resp.status_code == 200
    data = resp.json()
    assert data["source"] == "fallback"
    assert len(data["routes"]) == 1
    assert data["routes"][0]["distance_km"] > 100


@pytest.mark.asyncio
async def test_driver_route_update_requires_auth(client):
    resp = await client.put(
        "/api/rides/999/route",
        json={"polyline": [[23.81, 90.41], [22.35, 91.78]]},
    )
    assert resp.status_code == 401
