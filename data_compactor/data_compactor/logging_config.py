import logging
from logging.config import dictConfig


def configure_logging(logging_level):
    logging.config.dictConfig(
        {
            "version": 1,
            "root": {
                "handlers": ["console"],
                "level": logging_level,
            },
            "loggers": {
                "data_compactor": {
                    "handlers": ["console"],
                    "level": logging_level,
                    "propagate": False,
                },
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
