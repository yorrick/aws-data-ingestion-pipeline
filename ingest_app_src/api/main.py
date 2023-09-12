# Those imports MUST be at the top of the file so logging is configured before any other code is run
from api.logging_config import configure_logging, get_ingest_app_logger
import os
configure_logging(os.environ.get("LOGGING_LEVEL", "WARNING"))


import logging
from log_with_context import add_logging_context
from api.config import get_config
from api.xray import get_context_from_request
from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.responses import RedirectResponse
from fastapi.middleware.cors import CORSMiddleware
from fastapi.encoders import jsonable_encoder

from api.pydantic import pydantic_error_to_api_error
from api.v1.routers import router
from mangum import Mangum
from api.version import __version__


FASTAPI_DEBUG = os.environ.get("FASTAPI_DEBUG", "false").lower() in ["1", "true", "yes"]
ROOT_PATH = os.environ.get("ROOT_PATH", "")


app = FastAPI(
    title=f"Telemetry API ({os.environ.get('ACCOUNT_NAME')} / {os.environ.get('ENVIRONMENT_NAME')} in {os.environ.get('REGION')})",
    description=f"Capture and define new types of events",
    root_path=ROOT_PATH,
    version=__version__,
    contact={
        "name": "PHX Insights Team",
        "email": "hydra-insights-ops@phxlabs.ca",
    },
    debug=FASTAPI_DEBUG,
)
app.add_middleware(
    CORSMiddleware,
    # TODO define allowed origins explicitly?
    allow_origins="*",
    allow_credentials=False,
    allow_methods=["POST"],
    allow_headers=["*"],
)
# app.openapi_url = f"/prod/{app.openapi_url.lstrip('/')}"
app.include_router(router, prefix="/v1")


@app.get("/")
def read_root():
    return RedirectResponse(url="./docs")


@app.middleware("http")
async def load_config_and_setup_logging(request: Request, call_next):
    config = get_config()
    request.state.config = config

    # root_logger = logging.getLogger()
    root_logger = get_ingest_app_logger()

    logging_level = request.state.config["logging"]["log_level"]
    if not logging_level == logging.getLevelName(root_logger.base_logger.getEffectiveLevel()):
        root_logger.base_logger.setLevel(logging_level)

    xray_context = get_context_from_request(request)
    request.state.xray_context = xray_context

    # adding these to log context helps retrieve logs associated to X-Ray trace
    with add_logging_context(**xray_context):
        return await call_next(request)


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    # Get the original 'detail' list of errors
    details = exc.errors()

    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        content=jsonable_encoder(
            {"detail": [pydantic_error_to_api_error(error) for error in details]}
        ),
    )


# to make it work with Amazon Lambda, we create a handler object
handler = Mangum(app=app)
