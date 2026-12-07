from collections.abc import AsyncIterator

from sqlalchemy import inspect, select, text, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase

from .config import get_settings

settings = get_settings()

engine = create_async_engine(settings.database_url, pool_pre_ping=True)
SessionLocal = async_sessionmaker(engine, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


async def get_db() -> AsyncIterator[AsyncSession]:
    async with SessionLocal() as session:
        yield session


async def init_db() -> None:
    """Create the PostGIS extension (PostgreSQL only) and all tables."""
    from . import models  # noqa: F401  (register tables)

    async with engine.begin() as conn:
        if engine.dialect.name == "postgresql":
            await conn.execute(text("CREATE EXTENSION IF NOT EXISTS postgis"))
        await conn.run_sync(Base.metadata.create_all)
        await conn.run_sync(upgrade_schema)


# Columns added after the first release. create_all only creates MISSING TABLES, so a database created
# earlier needs them added. Each step is idempotent and runs on every start-up (cheap), and
# it is a no-op on a fresh database. Add new steps here when a model gains a column or index.
NEW_COLUMNS = [("rides", "starts_at"), ("bookings", "pickup_time"), ("bookings", "reminded_at")]


def upgrade_schema(sync_conn) -> None:
    existing = {table: {c["name"] for c in inspect(sync_conn).get_columns(table)} for table, _ in NEW_COLUMNS}
    timestamp = "TIMESTAMP WITH TIME ZONE" if sync_conn.dialect.name == "postgresql" else "DATETIME"
    for table, column in NEW_COLUMNS:
        if column not in existing[table]:
            sync_conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {column} {timestamp}"))
    sync_conn.execute(text("UPDATE rides SET starts_at = created_at WHERE starts_at IS NULL"))
    # Scheduling: a driver may hold several waiting rides; only one may be in progress
    sync_conn.execute(text("DROP INDEX IF EXISTS uq_one_active_ride_per_driver"))
    sync_conn.execute(text("CREATE UNIQUE INDEX IF NOT EXISTS uq_one_running_ride_per_driver ON rides (driver_id) WHERE status = 'in_progress'"))
    _grant_new_permissions(sync_conn)


# Permissions added after the first release. An admin who manages admins gets them too, so that someone can use them
# right after an upgrade (the admin can then change who has what). Idempotent: a permission is added only once.
NEW_PERMISSIONS = [
    "moderate_ratings",
    "manage_rides",
    "manage_finance",
    "manage_pricing",
    "manage_disputes",
]


def with_row_lock(stmt, db: AsyncSession):
    """Apply SELECT ... FOR UPDATE on PostgreSQL; no-op on SQLite (which uses DB-level write locks)."""
    bind = db.get_bind()
    if bind is not None and bind.dialect.name == "postgresql":
        return stmt.with_for_update()
    return stmt


def _grant_new_permissions(sync_conn) -> None:
    if "users" not in inspect(sync_conn).get_table_names():  # a database that is being created or upgraded from very early
        return
    users = Base.metadata.tables["users"]
    for uid, perms in sync_conn.execute(select(users.c.id, users.c.permissions).where(users.c.is_admin.is_(True))).all():
        perms = list(perms or [])
        if "manage_admins" not in perms:
            continue
        missing = [p for p in NEW_PERMISSIONS if p not in perms]
        if missing:
            sync_conn.execute(update(users).where(users.c.id == uid).values(permissions=perms + missing))
