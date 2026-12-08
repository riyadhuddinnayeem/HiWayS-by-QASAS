from datetime import datetime
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ContactMessage
from ..schemas import ContactIn, FareEstimateIn, FareSplitIn, OvershootIn, PlaceIn, RoutePreviewIn
from ..services import fare, geo, routing

router = APIRouter(prefix="/api", tags=["public"])


class DynamicEstimateIn(BaseModel):
    category: str
    pickup: PlaceIn
    dropoff: PlaceIn
    distance_km: float | None = Field(default=None, gt=0, le=3000)
    duration_min: float | None = Field(default=None, ge=0, le=7200)
    pickup_time: datetime | None = None
    trip_mode: Literal["shared", "private_full", "rental"] = "shared"


class RentalQuoteIn(BaseModel):
    category: str
    days: int = Field(default=1, ge=1, le=30)
    estimated_distance_km: float = Field(default=0.0, ge=0, le=5000)
    include_fuel: bool = False


@router.get("/health")
async def health():
    return {"status": "ok"}


@router.post("/contact", status_code=status.HTTP_201_CREATED)
async def contact(body: ContactIn, db: AsyncSession = Depends(get_db)):
    db.add(ContactMessage(name=body.name.strip(), email=body.email.lower(), message=body.message.strip()))
    await db.commit()
    return {"detail": "Message received"}


@router.get("/fare/categories")
async def categories():
    out = []
    for c in fare.RATE_CARDS.values():
        out.append(
            {
                "key": c.key,
                "label": c.label,
                "examples": c.examples,
                "seats_min": c.seats_min,
                "seats_max": c.seats_max,
                "fuel_min": c.fuel_min,
                "fuel_max": c.fuel_max,
                "fare_min": c.fare_min,
                "fare_max": c.fare_max,
                "rent_min": c.rent_min,
                "rent_max": c.rent_max,
            }
        )
    return out


@router.post("/fare/estimate")
async def estimate(body: FareEstimateIn):
    try:
        return fare.estimate_fare(body.category, body.distance_km, body.duration_min)
    except ValueError as e:
        raise HTTPException(422, str(e)) from e


@router.post("/fare/split")
async def split(body: FareSplitIn):
    try:
        return fare.split_fares(
            body.segments_km,
            [p.model_dump() for p in body.passengers],
            body.category,
            body.segment_delay_min,
        )
    except ValueError as e:
        raise HTTPException(422, str(e)) from e


@router.post("/fare/overshoot")
async def overshoot(body: OvershootIn):
    try:
        return fare.overshoot_fare(body.category, body.contracted_km, body.extra_km, body.extra_min)
    except ValueError as e:
        raise HTTPException(422, str(e)) from e


@router.post("/fare/dynamic-estimate")
async def dynamic_estimate(body: DynamicEstimateIn, db: AsyncSession = Depends(get_db)):
    try:
        return await fare.estimate_dynamic_fare(
            body.category,
            (body.pickup.lat, body.pickup.lng),
            (body.dropoff.lat, body.dropoff.lng),
            distance_km=body.distance_km,
            duration_min=body.duration_min,
            pickup_time=body.pickup_time,
            trip_mode=body.trip_mode,
            pickup_name=body.pickup.name,
            drop_name=body.dropoff.name,
            db=db,
        )
    except ValueError as e:
        raise HTTPException(422, str(e)) from e


@router.post("/fare/rental-quote")
async def rental_quote(body: RentalQuoteIn):
    try:
        return fare.estimate_rental_quote(
            body.category,
            days=body.days,
            estimated_distance_km=body.estimated_distance_km,
            include_fuel=body.include_fuel,
        )
    except ValueError as e:
        raise HTTPException(422, str(e)) from e


@router.post("/routes/preview")
async def preview_routes(body: RoutePreviewIn):
    """Calculate fastest + up to 2 alternative road routes across Bangladesh with calibrated ETA."""
    try:
        alts = await routing.route_alternatives(
            body.pickup.lat,
            body.pickup.lng,
            body.dropoff.lat,
            body.dropoff.lng,
            waypoints=[(w.lat, w.lng) for w in body.waypoints],
            max_alternatives=body.alternatives,
            pickup_time=body.pickup_time,
        )
    except ValueError as e:
        raise HTTPException(422, str(e)) from e
    return {
        "routes": [r.to_dict() for r in alts],
        "source": alts[0].source if alts else "fallback",
        "bd_bounds": geo.BD_BOUNDS,
    }
