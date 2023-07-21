"""
Small ip decryption thing for use on the command line.

Eg:
    cat ~/Downloads/6c2922a2-f670-4cf5-96c9-d017fb4d4e73.csv | python ./utils/decrypt_ip.py;

"""

import sys
from cryptography.fernet import Fernet
import base64
import os
import boto3

REGION = os.environ.get("AWS_REGION", "us-east-1")
BOTO_SESSION = boto3.Session(region_name=REGION)
KMS = BOTO_SESSION.client("kms")

DECRYPTION_KEY_ALIAS = 'arn:aws:kms:us-east-1:663016125506:alias/ingest-app-data-encryption-main'

DATA_KEYS = {}


def get_data_key(encrypted_data_key):

    """
    Grab our b64 plaintext data key from the cache or decrypt it.

    :param encrypted_data_key:
    :return:
    """

    if encrypted_data_key not in DATA_KEYS:
        # Decrypt the data key using AWS KMS
        response = KMS.decrypt(
            KeyId=DECRYPTION_KEY_ALIAS,
            CiphertextBlob=base64.b64decode(encrypted_data_key)
        )
        data_key_plaintext = base64.b64encode(
            response['Plaintext']
        )
        DATA_KEYS[encrypted_data_key] = data_key_plaintext

    return DATA_KEYS[encrypted_data_key]


def decrypt_data(data):

    """
    Decrypt data using the KMS key.
    """

    encrypted_data_key, cipher_text = data.split(':')

    data_key = get_data_key(encrypted_data_key)

    # Decrypt the data using the decrypted data key.
    f = Fernet(data_key)

    decrypted_data = f.decrypt(cipher_text)
    return decrypted_data.decode('utf-8')


def process_line(line):
    # Replace this function with your custom logic to process each line
    processed_line = decrypt_data(line)
    return processed_line


def main(skip_header=True):
    for i, line in enumerate(sys.stdin):
        if skip_header and i == 0:
            continue

        processed_line = process_line(line)
        print(processed_line)


if __name__ == "__main__":
    main()
