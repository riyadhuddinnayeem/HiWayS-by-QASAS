import base64
import re
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import get_db
from ..deps import require_driver
from ..models import Corridor, DriverVehicle, DriverVerification, User
from ..schemas import CorridorIn, VehicleIn, VerificationSubmitIn
from ..services import fare
from ..services.realtime import manager
from ..services.serialize import get_vehicle, now, vehicle_out, verification_out

router = APIRouter(prefix="/api/drivers/me", tags=["driver"])

_DATA_URL_PARSE = re.compile(r"^data:(image/(?:png|jpeg|jpg|webp)|application/pdf);base64,([A-Za-z0-9+/=\s]+)$")
_MIME_EXT = {
    "image/png": "png",
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/webp": "webp",
    "application/pdf": "pdf",
}


def _save_doc_to_disk(driver_id: int, kind: str, data_url: str) -> str:
    """Decode a base64 data URL and persist it under uploads/verifications/, returning the relative path."""
    m = _DATA_URL_PARSE.match(data_url.strip())
    if not m:
        raise HTTPException(422, "Invalid document data URL")
    mime, b64 = m.group(1), m.group(2)
    ext = _MIME_EXT[mime]
    raw = base64.b64decode(b64)
    base_dir = Path(get_settings().uploads_dir) / "verifications"
    base_dir.mkdir(parents=True, exist_ok=True)
    filename = f"driver_{driver_id}_{kind}.{ext}"
    full_path = base_dir / filename
    full_path.write_bytes(raw)
    return f"verifications/{filename}"


def corridor_out(c: Corridor) -> dict:
    return {
        "id": c.id,
        "name": c.name,
        "origin": {"name": c.origin_name, "lat": c.origin_lat, "lng": c.origin_lng},
        "destination": {"name": c.dest_name, "lat": c.dest_lat, "lng": c.dest_lng},
        "via": [{"lat": lat, "lng": lng} for lat, lng in (c.via or [])],
        "width_km": c.width_km,
    }


@router.get("/vehicle")
async def my_vehicle(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    return vehicle_out(await get_vehicle(db, user.id))


@router.put("/vehicle")
async def set_vehicle(body: VehicleIn, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    if body.category not in fare.RATE_CARDS:
        raise HTTPException(422, f"Unknown vehicle category: {body.category}")
    card = fare.RATE_CARDS[body.category]
    seats = body.seats or card.seats_max
    if not (card.seats_min <= seats <= card.seats_max):
        raise HTTPException(422, f"A {card.label} has {card.seats_min} to {card.seats_max} passenger seats")
    vehicle = await get_vehicle(db, user.id)
    if vehicle is None:
        vehicle = DriverVehicle(driver_id=user.id, category=body.category, plate=body.plate.strip().upper(), model=body.model, seats=seats)
        db.add(vehicle)
    else:
        vehicle.category, vehicle.plate, vehicle.model, vehicle.seats = body.category, body.plate.strip().upper(), body.model, seats
    await db.commit()
    manager.set_driver_category(user.id, vehicle.category)
    return vehicle_out(vehicle)


@router.get("/corridors")
async def list_corridors(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    return [corridor_out(c) for c in (await db.scalars(select(Corridor).where(Corridor.driver_id == user.id).order_by(Corridor.id))).all()]


@router.post("/corridors", status_code=status.HTTP_201_CREATED)
async def add_corridor(body: CorridorIn, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    count = len((await db.scalars(select(Corridor.id).where(Corridor.driver_id == user.id))).all())
    if count >= 20:
        raise HTTPException(409, "You can save up to 20 corridors")
    c = Corridor(
        driver_id=user.id,
        name=body.name.strip(),
        origin_name=body.origin.name, origin_lat=body.origin.lat, origin_lng=body.origin.lng,
        dest_name=body.destination.name, dest_lat=body.destination.lat, dest_lng=body.destination.lng,
        via=[[p.lat, p.lng] for p in body.via],
        width_km=body.width_km,
    )
    db.add(c)
    await db.commit()
    await db.refresh(c)
    return corridor_out(c)


@router.delete("/corridors/{corridor_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_corridor(corridor_id: int, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    c = await db.get(Corridor, corridor_id)
    if c is None or c.driver_id != user.id:
        raise HTTPException(404, "Corridor not found")
    await db.delete(c)
    await db.commit()


@router.get("/verification")
async def my_verification(user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    v = await db.scalar(select(DriverVerification).where(DriverVerification.driver_id == user.id))
    return verification_out(v, include_docs=True)


@router.put("/verification")
async def submit_verification(body: VerificationSubmitIn, user: User = Depends(require_driver), db: AsyncSession = Depends(get_db)):
    v = await db.scalar(select(DriverVerification).where(DriverVerification.driver_id == user.id))
    lic_num = re.sub(r"\s+", "", body.license_number.strip().upper())
    lic_exp = body.license_expiry.strip() if body.license_expiry else None
    nid = re.sub(r"[\s\-]+", "", body.nid_number.strip()) if body.nid_number else None

    # Check unique licence & NID across other drivers
    lic_clash = await db.scalar(
        select(DriverVerification.id).where(
            DriverVerification.license_number == lic_num,
            DriverVerification.driver_id != user.id,
        )
    )
    if lic_clash is not None:
        raise HTTPException(status.HTTP_409_CONFLICT, "This driving licence number is already registered to another driver")
    if nid is not None:
        nid_clash = await db.scalar(
            select(DriverVerification.id).where(
                DriverVerification.nid_number == nid,
                DriverVerification.driver_id != user.id,
            )
        )
        if nid_clash is not None:
            raise HTTPException(status.HTTP_409_CONFLICT, "This NID number is already registered to another driver")

    lic_path = _save_doc_to_disk(user.id, "license", body.license_doc_data) if body.license_doc_data else None
    veh_path = _save_doc_to_disk(user.id, "vehicle", body.vehicle_doc_data) if body.vehicle_doc_data else None

    if v is None:
        v = DriverVerification(
            driver_id=user.id,
            license_number=lic_num,
            license_expiry=lic_exp,
            nid_number=nid,
            license_doc_path=lic_path,
            license_doc_data=None,
            license_doc_name=body.license_doc_name,
            vehicle_doc_path=veh_path,
            vehicle_doc_data=None,
            vehicle_doc_name=body.vehicle_doc_name,
            status="pending",
            submitted_at=now(),
        )
        db.add(v)
    else:
        v.license_number = lic_num
        v.license_expiry = lic_exp
        v.nid_number = nid
        if body.license_doc_data is not None:
            v.license_doc_path = lic_path
            v.license_doc_data = None
            v.license_doc_name = body.license_doc_name
        if body.vehicle_doc_data is not None:
            v.vehicle_doc_path = veh_path
            v.vehicle_doc_data = None
            v.vehicle_doc_name = body.vehicle_doc_name
        v.status = "pending"
        v.admin_note = None
        v.reviewed_by = None
        v.reviewed_at = None
        v.submitted_at = now()
    user.driving_license = lic_num
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, "Licence number or NID is already registered to another driver")
    await db.refresh(v)
    return verification_out(v, include_docs=True)
