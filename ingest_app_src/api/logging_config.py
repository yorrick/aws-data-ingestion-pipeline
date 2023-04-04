import logging.config


def get_ingest_app_logger():
    return logging.getLogger("ingest_app")


def configure_logging(root_handler_logging_level):
    print(f"<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<< Configuring logging with root_handler_logging_level: {root_handler_logging_level}")

    logging.config.dictConfig(
        {
            "version": 1,
            "root": {
                "handlers": ["console"],
                "level": root_handler_logging_level,
            },
            "loggers": {
                "boto3": {
                    "handlers": ["console"],
                    "level": "INFO",
                    "propagate": False,
                },
                "botocore": {
                    "handlers": ["console"],
                    "level": "WARNING",
                    "propagate": False,
                },
                "urllib3": {
                    "handlers": ["console"],
                    "level": "WARNING",
                    "propagate": False,
                },
                "mangum": {
                    "handlers": ["console"],
                    "level": "WARNING",
                    "propagate": False,
                },
                "faker": {
                    "handlers": ["console"],
                    "level": "WARNING",
                    "propagate": False,
                },
            },
            "handlers": {
                "console": {
                    "level": "DEBUG",
                    "class": "logging.StreamHandler",
                    "formatter": "json",
                }
            },
            "formatters": {
                "json": {
                    "format": "%(name)s - %(levelname)s - %(message)s",
                    "class": "pythonjsonlogger.jsonlogger.JsonFormatter",
                }
            },
        }
    )
