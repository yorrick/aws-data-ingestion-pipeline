import base64
import os
from dataclasses import dataclass

import boto3
from botocore.exceptions import ClientError
from api.logging_config import get_ingest_app_logger


logger = get_ingest_app_logger()


REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")
kms_client = boto3.client("kms", region_name=REGION)


@dataclass
class KMSDataKey:
    encrypted: bytes
    plaintext: bytes


def create_data_key(key_alias: str, key_spec: str):
    """
    Generates a unique symmetric data key for client-side encryption.
    """
    try:
        response = kms_client.generate_data_key(KeyId=key_alias,
                                                KeySpec=key_spec)
    except ClientError as e:
        logger.error(e)
        return None, None

    return KMSDataKey(
        encrypted=base64.b64encode(response['CiphertextBlob']),
        plaintext=base64.b64encode(response['Plaintext'])
    )
