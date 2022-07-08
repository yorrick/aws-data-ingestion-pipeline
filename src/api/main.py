import os

from fastapi import FastAPI
from starlette.responses import RedirectResponse

from api.v1.routers import router
from mangum import Mangum
from api.version import __version__


ROOT_PATH = os.environ.get("ROOT_PATH", "")
app = FastAPI(
    title=f"Telemetry API ({os.environ.get('ACCOUNT_NAME')} / {os.environ.get('PIPELINE_NAME')} in {os.environ.get('REGION')})",
    description=f"Capture events, and define new types of events",
    root_path=ROOT_PATH,
    version=__version__,
    contact={
        "name": "PHX Insights Team",
        "email": "yjansen@phxlabs.ca",
    },
)
# app.openapi_url = f"/prod/{app.openapi_url.lstrip('/')}"
app.include_router(router, prefix="/v1")


@app.get("/")
def read_root():
    return RedirectResponse(url="./docs")


# to make it work with Amazon Lambda, we create a handler object
handler = Mangum(app=app)
