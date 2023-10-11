import boto3
from botocore.config import Config
import os


# TODO centralize boto3 client creation?
_kinesis_client = None
_secrets_manager_client = None


def get_kinesis_client() -> boto3.client:
    global _kinesis_client

    if _kinesis_client is None:
        config = Config(
            region_name=os.environ["REGION"],
            retries={"max_attempts": 20, "mode": "standard"},
        )
        _kinesis_client = boto3.client("kinesis", config=config)

    return _kinesis_client


def get_secrets_manager_client() -> boto3.client:
    global _secrets_manager_client

    if _secrets_manager_client is None:
        config = Config(
            region_name=os.environ["REGION"],
        )
        _secrets_manager_client = boto3.client("secretsmanager", config=config)

    return _secrets_manager_client
