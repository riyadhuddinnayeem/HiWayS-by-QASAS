from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..deps import get_current_user
from ..models import SavedPlace, User
from ..services.serialize import aware

router = APIRouter(prefix="/api/places/saved", tags=["places"])


class SavedPlaceIn(BaseModel):
    label: str = Field(min_length=1, max_length=64)
    name: str = Field(min_length=1, max_length=160)
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)


def _saved_place_out(p: SavedPlace) -> dict:
    return {
        "id": p.id,
        "label": p.label,
        "name": p.name,
        "lat": p.lat,
        "lng": p.lng,
        "created_at": aware(p.created_at),
    }


@router.get("")
async def list_saved_places(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.scalars(
            select(SavedPlace).where(SavedPlace.user_id == user.id).order_by(SavedPlace.id.asc())
        )
    ).all()
    return [_saved_place_out(p) for p in rows]


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_saved_place(
    body: SavedPlaceIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    place = SavedPlace(
        user_id=user.id,
        label=body.label.strip(),
        name=body.name.strip(),
        lat=body.lat,
        lng=body.lng,
    )
    db.add(place)
    await db.commit()
    await db.refresh(place)
    return _saved_place_out(place)


@router.delete("/{place_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_saved_place(
    place_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    place = await db.scalar(
        select(SavedPlace).where(SavedPlace.id == place_id, SavedPlace.user_id == user.id)
    )
    if place is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Saved place not found")
    await db.delete(place)
    await db.commit()
