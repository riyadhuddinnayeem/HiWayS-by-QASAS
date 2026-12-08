import httpx
import pytest

from app.config import Settings
from app.services import geocode

from .conftest import login

REAL_CLIENT = httpx.AsyncClient  # captured once: later tests patch the name inside the geocode module

SAVAR = {
    "lat": "23.8477000", "lon": "90.2587000", "type": "town", "category": "place", "name": "Savar",
    "display_name": "Savar, Savar Subdistrict, Dhaka District, Dhaka Division, 1340, Bangladesh",
}
SAVAR["address"] = {"town": "Savar", "country_code": "bd"}
SUBDISTRICT = {
    "lat": "23.8875672", "lon": "90.2926034", "type": "administrative", "category": "boundary", "name": "Savar Subdistrict",
    "display_name": "Savar Subdistrict, Dhaka District, Dhaka Division, Bangladesh",
}


@pytest.fixture(autouse=True)
def clean_state():
    geocode.cache.clear()
    geocode._calls.clear()
    yield
    geocode.cache.clear()
    geocode._calls.clear()


def fake_upstream(monkeypatch, responder):
    calls = []

    async def fake(path, params):
        calls.append((path, params))
        return responder(path, params)

    monkeypatch.setattr(geocode, "_fetch", fake)
    return calls


async def rider(client):
    return await login(client, "passenger@gmail.com", "test-passenger-pw")


async def test_search_normalises_results_and_caches_them(client, monkeypatch):
    calls = fake_upstream(monkeypatch, lambda path, params: [SAVAR, SUBDISTRICT])
    h = await rider(client)
    r = await client.get("/api/places/search?q=Savar", headers=h)
    assert r.status_code == 200
    first = r.json()[0]
    assert first == {"name": "Savar", "detail": "Savar Subdistrict, Dhaka District, Dhaka Division", "lat": 23.8477, "lng": 90.2587, "kind": "town", "country": "bd"}
    assert len(r.json()) == 2
    assert calls[0][0] == "search" and calls[0][1]["countrycodes"] == "bd" and calls[0][1]["q"] == "Savar"

    again = await client.get("/api/places/search?q=%20savar%20", headers=h)  # same query after cleaning and case folding
    assert again.json() == r.json()
    assert len(calls) == 1  # the second answer came from the cache


async def test_search_needs_login_and_three_characters(client):
    assert (await client.get("/api/places/search?q=Savar")).status_code == 401
    h = await rider(client)
    assert (await client.get("/api/places/search?q=Sa", headers=h)).status_code == 422
    assert (await client.get("/api/places/search?q=" + "x" * 101, headers=h)).status_code == 422


async def test_results_at_the_same_spot_are_merged_and_bad_rows_skipped(client, monkeypatch):
    twin = {**SAVAR, "name": "Savar Bazar"}  # same coordinates
    junk = [{"display_name": "No coordinates"}, {"lat": "x", "lon": "y", "name": "Broken"}, {"lat": "1", "lon": "2", "display_name": ""}]
    fake_upstream(monkeypatch, lambda path, params: [SAVAR, twin, *junk])
    r = await client.get("/api/places/search?q=Savar", headers=await rider(client))
    assert [p["name"] for p in r.json()] == ["Savar"]


async def test_upstream_failure_is_a_503_not_a_crash(client, monkeypatch):
    def boom(path, params):
        raise geocode.GeocoderUnavailable("down")

    fake_upstream(monkeypatch, boom)
    h = await rider(client)
    r = await client.get("/api/places/search?q=Savar", headers=h)
    assert r.status_code == 503 and "city" in r.json()["detail"]
    assert (await client.get("/api/places/reverse?lat=23.8&lng=90.3", headers=h)).status_code == 503


async def test_reverse_names_a_point_and_handles_open_water(client, monkeypatch):
    def answer(path, params):
        if params["lat"] > 23:
            return {**SAVAR, "lat": "23.85", "lon": "90.26", "name": "Dogormora", "type": "quarter",
                    "display_name": "Dogormora, Boktarpur, Savar, Dhaka District, 1340, Bangladesh"}
        return {"error": "Unable to geocode"}

    calls = fake_upstream(monkeypatch, answer)
    h = await rider(client)
    r = await client.get("/api/places/reverse?lat=23.8456&lng=90.2573", headers=h)
    place = r.json()
    assert place["name"] == "Dogormora" and place["detail"].startswith("Boktarpur")
    assert place["country"] == "bd"
    assert (place["lat"], place["lng"]) == (23.8456, 90.2573)  # keeps the clicked point
    sea = await client.get("/api/places/reverse?lat=21.0&lng=90.0", headers=h)
    assert sea.status_code == 200 and sea.json() is None
    await client.get("/api/places/reverse?lat=23.8457&lng=90.2574", headers=h)  # about 10 m away: cached
    assert [c[0] for c in calls] == ["reverse", "reverse"]
    assert (await client.get("/api/places/reverse?lat=95&lng=90", headers=h)).status_code == 422


async def test_each_user_has_a_search_budget(client, monkeypatch):
    fake_upstream(monkeypatch, lambda path, params: [SAVAR])
    monkeypatch.setattr(geocode, "USER_LIMIT", 3)
    h = await rider(client)
    codes = [(await client.get(f"/api/places/search?q=Place{i}", headers=h)).status_code for i in range(5)]
    assert codes == [200, 200, 200, 429, 429]
    other = await login(client, "admin@gmail.com", "test-admin-pw")  # another user is not affected
    assert (await client.get("/api/places/search?q=Place9", headers=other)).status_code == 200


# --- the real upstream call (HTTP mocked) ---------------------------------------------------


def patch_http(monkeypatch, handler, **settings):
    seen = []

    def respond(request: httpx.Request):
        seen.append(request)
        return handler(request)

    monkeypatch.setattr(geocode.httpx, "AsyncClient", lambda **kw: REAL_CLIENT(transport=httpx.MockTransport(respond), **kw))
    monkeypatch.setattr(geocode, "get_settings", lambda: Settings(geocoder_min_interval=0, **settings))
    return seen


async def test_upstream_request_is_polite_and_scoped_to_bangladesh(monkeypatch):
    seen = patch_http(monkeypatch, lambda req: httpx.Response(200, json=[SAVAR]), geocoder_email="ops@example.org")
    out = await geocode.search("Savar")
    assert out[0]["name"] == "Savar"
    req = seen[0]
    assert req.url.path == "/search"
    assert req.headers["user-agent"].startswith("HiWayS/")
    q = dict(req.url.params)
    assert q["countrycodes"] == "bd" and q["format"] == "jsonv2" and q["email"] == "ops@example.org" and q["accept-language"] == "en,bn"


async def test_no_email_is_sent_unless_configured(monkeypatch):
    seen = patch_http(monkeypatch, lambda req: httpx.Response(200, json=[]))
    await geocode.search("Nowhere town")
    assert "email" not in dict(seen[0].url.params)


async def test_upstream_errors_and_bad_payloads_become_unavailable(monkeypatch):
    patch_http(monkeypatch, lambda req: httpx.Response(500))
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar")
    patch_http(monkeypatch, lambda req: httpx.Response(200, text="<html>not json</html>"))
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar two")
    patch_http(monkeypatch, lambda req: (_ for _ in ()).throw(httpx.ConnectTimeout("slow")))
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar three")


async def test_failures_are_not_cached(monkeypatch):
    patch_http(monkeypatch, lambda req: httpx.Response(503))
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar")
    patch_http(monkeypatch, lambda req: httpx.Response(200, json=[SAVAR]))
    assert (await geocode.search("Savar"))[0]["name"] == "Savar"


async def test_switched_off_geocoder_is_unavailable(monkeypatch):
    monkeypatch.setattr(geocode, "get_settings", lambda: Settings(geocoder_enabled=False))
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar")


async def test_calls_are_spaced_out(monkeypatch):
    import time

    stamps = []

    def handler(req):
        stamps.append(time.monotonic())
        return httpx.Response(200, json=[])

    monkeypatch.setattr(geocode.httpx, "AsyncClient", lambda **kw: REAL_CLIENT(transport=httpx.MockTransport(handler), **kw))
    monkeypatch.setattr(geocode, "get_settings", lambda: Settings(geocoder_min_interval=0.3))
    monkeypatch.setattr(geocode, "_last_call", 0.0)
    await geocode.search("first place")
    await geocode.search("second place")
    await geocode.search("third place")
    assert stamps[1] - stamps[0] >= 0.28 and stamps[2] - stamps[1] >= 0.28


async def test_a_long_queue_is_refused_instead_of_waiting_forever(monkeypatch):
    monkeypatch.setattr(geocode, "_waiting", geocode.MAX_WAITING)
    with pytest.raises(geocode.GeocoderUnavailable):
        await geocode.search("Savar")


async def test_reverse_reports_the_country_so_the_screen_can_refuse_foreign_points(client, monkeypatch):
    belonia = {"lat": "23.2", "lon": "91.6", "name": "Hrishyamukh", "type": "village", "address": {"country_code": "in", "state": "Tripura"},
               "display_name": "Hrishyamukh, Belonia, South Tripura, Tripura, India"}
    fake_upstream(monkeypatch, lambda path, params: belonia)
    r = await client.get("/api/places/reverse?lat=23.2&lng=91.6", headers=await rider(client))
    assert r.json()["country"] == "in"
