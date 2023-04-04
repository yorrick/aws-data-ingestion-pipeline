import json
from typing import Dict, Any
import os
import smart_open
from api.logging_config import get_ingest_app_logger


logger = get_ingest_app_logger()


def get_config() -> Dict[str, Any]:
    config_endpoint = os.environ.get("CONFIG_ENDPOINT", "file://ingest_app_src/local-config.json")

    with smart_open.open(config_endpoint) as config:
        config = json.loads("".join(config.readlines()))
    logger.debug("config", extra=config)
    return config


def get_lock_telemetry_models(config) -> bool:
    return config[os.environ.get("MODEL_LOCK_FEATURE_FLAG_NAME", "model_lock")]["enabled"]
