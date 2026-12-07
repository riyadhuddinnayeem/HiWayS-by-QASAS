import asyncio
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings
from .database import SessionLocal, init_db
from .routers import (
    admin,
    auth,
    bids,
    chat,
    disputes,
    drivers,
    notifications,
    payments,
    places,
    places_saved,
    public,
    ratings,
    realtime,
    rentals,
    requests,
    rides,
    safety,
)
from .seed import seed_users
from .services.reminders import reminder_loop


@asynccontextmanager
async def lifespan(_: FastAPI):
    await init_db()
    if get_settings().seed_demo_accounts:
        async with SessionLocal() as db:
            await seed_users(db)
    reminders = asyncio.create_task(reminder_loop()) if get_settings().reminders_enabled else None
    try:
        yield
    finally:
        if reminders:
            reminders.cancel()
            with suppress(asyncio.CancelledError):
                await reminders


app = FastAPI(title="HiWayS API", version="0.1.0", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=get_settings().cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(public.router)
app.include_router(auth.router)
app.include_router(admin.router)
app.include_router(drivers.router)
app.include_router(requests.router)
app.include_router(bids.router)
app.include_router(rides.router)
app.include_router(ratings.router)
app.include_router(places.router)
app.include_router(places_saved.router)
app.include_router(realtime.router)
app.include_router(chat.router)
app.include_router(safety.router)
app.include_router(rentals.router)
app.include_router(payments.router)
app.include_router(notifications.router)
app.include_router(disputes.router)
