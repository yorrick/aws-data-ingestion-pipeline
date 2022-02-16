from fastapi import APIRouter
from api.v1.endpoints import events


router = APIRouter()
router.include_router(events.router, tags=["Event capture"])
