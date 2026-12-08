"""Demo accounts (one passenger, one driver, one admin).

Creates testable demo accounts on startup when SEED_DEMO_ACCOUNTS=true (or manually via
`python -m app.seed`). Passwords default to `HiWayS` for local testing and can be
overridden via backend/.env (git-ignored):

    SEED_PASSENGER_PASSWORD  ->  passenger@gmail.com  (rider)
    SEED_DRIVER_PASSWORD     ->  driver@gmail.com     (driver, verified, with a sedan)
    SEED_ADMIN_PASSWORD      ->  admin@gmail.com      (admin, all permissions)

Existing accounts are never overwritten. Set SEED_DEMO_ACCOUNTS=false on a public server.
"""

import asyncio
import logging

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from .config import get_settings
from .models import DriverVehicle, DriverVerification, User
from .permissions import ALL_PERMISSIONS
from .security import hash_password

log = logging.getLogger("hiways.seed")

# (setting name holding the password, account details)
SEED_ACCOUNTS = [
    ("seed_admin_password", dict(full_name="Demo Admin", username="demo_admin", email="admin@gmail.com", is_admin=True, is_rider=False, is_driver=False)),
    ("seed_driver_password", dict(full_name="Demo Driver", username="demo_driver", email="driver@gmail.com", is_admin=False, is_rider=False, is_driver=True)),
    ("seed_passenger_password", dict(full_name="Demo Passenger", username="demo_passenger", email="passenger@gmail.com", is_admin=False, is_rider=True, is_driver=False)),
]


async def seed_users(db: AsyncSession) -> int:
    settings = get_settings()
    created = 0
    for password_setting, spec in SEED_ACCOUNTS:
        password = getattr(settings, password_setting) or "HiWayS"
        if not password:
            log.info("Skipping %s: %s is not set", spec["email"], password_setting.upper())
            continue
        user = await db.scalar(select(User).where(or_(User.username == spec["username"], User.email == spec["email"])))
        if not user:
            user = User(
                full_name=spec["full_name"],
                username=spec["username"],
                email=spec["email"],
                password_hash=hash_password(password),
                is_admin=spec["is_admin"],
                is_rider=spec["is_rider"],
                is_driver=spec["is_driver"],
                permissions=list(ALL_PERMISSIONS) if spec["is_admin"] else [],
            )
            db.add(user)
            await db.flush()
            created += 1
        if spec["is_driver"] and user.is_driver:
            if not await db.scalar(select(DriverVehicle.id).where(DriverVehicle.driver_id == user.id)):
                db.add(DriverVehicle(driver_id=user.id, category="sedan", plate="DHA-GA-12-3456", model="Toyota Axio", seats=4))
            if not await db.scalar(select(DriverVerification.id).where(DriverVerification.driver_id == user.id)):
                db.add(DriverVerification(driver_id=user.id, license_number="DEMO-LICENSE-0001", license_expiry="2030-12-31", nid_number="DEMO-NID-0001", status="approved"))
    await db.commit()
    return created


async def _main() -> None:
    from .database import SessionLocal, init_db

    await init_db()
    async with SessionLocal() as db:
        print(f"Seeded {await seed_users(db)} new account(s)")


if __name__ == "__main__":
    asyncio.run(_main())
