from fastapi import APIRouter
from api.v1.endpoints import events, models


router = APIRouter()
router.include_router(events.router, tags=["Event capture"])
router.include_router(models.router, tags=["Model definition"])
