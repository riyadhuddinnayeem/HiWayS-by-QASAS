from fastapi import APIRouter, Depends, HTTPException, Query

from ..deps import get_current_user
from ..models import User
from ..services import geocode

router = APIRouter(prefix="/api/places", tags=["places"])

UNAVAILABLE = "Place search is temporarily unavailable. Pick a city from the list or click the map instead."


def _guard(user: User) -> None:
    if not geocode.user_allowed(user.id):
        raise HTTPException(429, "Too many searches. Wait a moment and try again.")


@router.get("/search")
async def search_places(q: str = Query(min_length=3, max_length=100), user: User = Depends(get_current_user)):
    """Find places in Bangladesh by name: towns, areas, landmarks, addresses."""
    _guard(user)
    try:
        return await geocode.search(q)
    except geocode.GeocoderUnavailable:
        raise HTTPException(503, UNAVAILABLE) from None


@router.get("/reverse")
async def reverse_place(lat: float = Query(ge=-90, le=90), lng: float = Query(ge=-180, le=180), user: User = Depends(get_current_user)):
    """The place name at a map point (null when the point has no name, for example open water)."""
    _guard(user)
    try:
        return await geocode.reverse(lat, lng)
    except geocode.GeocoderUnavailable:
        raise HTTPException(503, UNAVAILABLE) from None
