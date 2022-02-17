from fastapi import APIRouter
from api.models import MetaModel
from api.model_store import store, create_model_dynamically


router = APIRouter()


@router.post("/model/", status_code=201)
# TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
async def register_model(model: MetaModel):
    # MetaModel is only used to validate input, then we create a model from json we get
    store.save_model(create_model_dynamically(model.json()))
    return {'model_registered': model}
