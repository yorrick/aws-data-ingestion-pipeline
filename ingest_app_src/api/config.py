import json
from typing import Dict, Any
import os
import smart_open
from api.logging_config import get_ingest_app_logger


logger = get_ingest_app_logger()


def get_config() -> Dict[str, Any]:
    # USE_DYNAMIC_CONFIGURATION_FOR_TELEMETRY_API is only present while running in AWS
    use_dynamic_configuration_for_telemetry_api = os.environ.get(
        "USE_DYNAMIC_CONFIGURATION_FOR_TELEMETRY_API"
    )
    use_dynamic_configuration_for_telemetry_api = (
        use_dynamic_configuration_for_telemetry_api.lower() in ["1", "true", "yes"]
        if use_dynamic_configuration_for_telemetry_api is not None
        else None
    )

    # False => use environment variables
    if use_dynamic_configuration_for_telemetry_api is False:
        config = {
            "model_lock": {
                "enabled": os.environ["LOCK_TELEMETRY_MODELS"].lower()
                in ["1", "true", "yes"]
            },
            "logging": {
                "log_level": os.environ["LOGGING_LEVEL"],
                "error_logging_mode": os.environ["ERROR_LOGGING_MODE"],
            },
            "models_ttl_in_seconds": int(os.environ["MODELS_TTL_IN_SECONDS"]),
            "allow_event_id_override": os.environ["ALLOW_EVENT_ID_OVERRIDE"].lower()
            in ["1", "true", "yes"],
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": int(
                    os.environ["KINESIS_RETRIES_STOP_AFTER_IN_SECONDS"]
                ),
                "kinesis_max_records_per_put": int(
                    os.environ["KINESIS_MAX_RECORDS_PER_PUT"]
                ),
                "aggregated_record_max_size_in_bytes": int(
                    os.environ["AGGREGATED_RECORD_MAX_SIZE_IN_BYTES"]
                ),
            },
            "model_validation": {
                "allow_extra_fields": os.environ.get(
                    "MODEL_VALIDATION_ALLOW_EXTRA_FIELDS", "false"
                ).lower()
                == "true"
            },
        }
    # True => use AppConfig
    elif use_dynamic_configuration_for_telemetry_api is True:
        config = read_from_endpoint(os.environ.get("CONFIG_ENDPOINT"))
    # None => use local config
    elif use_dynamic_configuration_for_telemetry_api is None:
        config = read_from_endpoint("file://ingest_app_src/local-config.json")
    else:
        raise ValueError(
            f"Unexpected value for USE_DYNAMIC_CONFIGURATION_FOR_TELEMETRY_API: {use_dynamic_configuration_for_telemetry_api}"
        )

    logger.debug("config", extra=config)
    return config


def read_from_endpoint(config_endpoint: str) -> Dict[str, Any]:
    with smart_open.open(config_endpoint) as config:
        return json.loads("".join(config.readlines()))


def get_lock_telemetry_models(config) -> bool:
    return config[os.environ.get("MODEL_LOCK_FEATURE_FLAG_NAME", "model_lock")][
        "enabled"
    ]


def get_model_validation_allow_extra_fields(config) -> bool:
    return config[
        os.environ.get(
            "MODEL_VALIDATION_FEATURE_FLAG_NAME",
            "model_validation",
        )
    ]["allow_extra_fields"]
