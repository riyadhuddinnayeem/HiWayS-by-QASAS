import os
import tempfile

# Must be set before the app is imported: tests use a throwaway SQLite file.
_tmp = tempfile.mkdtemp(prefix="hiways_test_")
os.environ["DATABASE_URL"] = f"sqlite+aiosqlite:///{_tmp}/test.db"
os.environ["SECRET_KEY"] = "test-secret"
os.environ["SEED_DEMO_ACCOUNTS"] = "true"
# Throwaway test-only passwords for the seeded admin (a@gmail.com) and passenger (p@gmail.com).
# The demo driver is not seeded in tests, so driver pools and counts stay deterministic.
os.environ["SEED_ADMIN_PASSWORD"] = "test-admin-pw"
os.environ["SEED_PASSENGER_PASSWORD"] = "test-passenger-pw"
os.environ["SEED_DRIVER_PASSWORD"] = ""
os.environ["REMINDERS_ENABLED"] = "false"  # tests call send_due_reminders directly
os.environ["REQUIRE_DRIVER_VERIFICATION"] = "false"  # legacy tests; dedicated tests toggle True
os.environ["REQUIRE_PICKUP_PIN"] = "false"  # legacy tests; dedicated tests toggle True
os.environ["OSRM_ENABLED"] = "false"
os.environ["WEATHER_ENABLED"] = "false"
os.environ["OTP_DEBUG_ECHO"] = "true"
os.environ["UPLOADS_DIR"] = f"{_tmp}/uploads"

import pytest_asyncio  # noqa: E402
from httpx import ASGITransport, AsyncClient  # noqa: E402

from app.main import app, lifespan  # noqa: E402


@pytest_asyncio.fixture
async def client():
    async with lifespan(app):
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
            yield c


async def login(client: AsyncClient, identifier: str, password: str) -> dict:
    r = await client.post("/api/auth/login", json={"identifier": identifier, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}
