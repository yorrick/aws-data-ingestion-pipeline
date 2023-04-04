import logging
import time

from api.config import get_config
from api.logging_config import configure_logging
import os
configure_logging(os.environ.get("LOGGING_LEVEL", "WARNING"))


from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.responses import RedirectResponse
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
        "email": "yjansen@phxlabs.ca",
    },
    debug=FASTAPI_DEBUG,
)
# app.openapi_url = f"/prod/{app.openapi_url.lstrip('/')}"
app.include_router(router, prefix="/v1")


@app.get("/")
def read_root():
    return RedirectResponse(url="./docs")


@app.middleware("http")
async def load_config_and_configure_logging_level(request: Request, call_next):
    config = get_config()
    request.state.config = config

    print("=========================================")
    # logger = get_ingest_app_logger()

    # print(logger.handlers)
    #
    # logger.debug(">>>>>>>>>>>>>>>>>>>> Test logging level DEBUG")
    # logger.info(">>>>>>>>>>>>>>>>>>>> Test logging level INFO")
    # logger.warning(">>>>>>>>>>>>>>>>>>>> Test logging level WARNING")
    # logger.error(">>>>>>>>>>>>>>>>>>>> Test logging level ERROR")
    #
    # print("logger", logger)
    print(request.state.config)

    # if not request.state.config["logging"]["log_level"] == logging.getLevelName(logger.getEffectiveLevel()):
    #     print("Reconfiguring logging level")
    #     # logging.getLogger().setLevel(request.state.config["logging"]["log_level"])
    #     # configure_logging(request.state.config["logging"]["log_level"])
    #     # logging.basicConfig(level=request.state.config["logging"]["log_level"])
    #     logger.setLevel(request.state.config["logging"]["log_level"])
    # else:
    #     print("Logging level already set")

    # print("logger", logger)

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
