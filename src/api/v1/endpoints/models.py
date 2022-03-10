from fastapi import APIRouter, HTTPException
from api.models import MetaModel
from api.model_store import store, create_model_dynamically
import boto3
from botocore.exceptions import ClientError
import os


router = APIRouter()


GLUE_DATABASE_NAME = os.environ.get("GLUE_DATABASE_NAME")
FIREHOSE_OUTPUT_PATH = os.environ.get("FIREHOSE_OUTPUT_PATH")


@router.post("/model/", status_code=201)
# TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
async def register_model(model: MetaModel):
    # MetaModel is only used to validate input, then we create a model from json we get
    # FIXME save_model changes the schema but it should not
    store.save_model(create_model_dynamically(model.json()))

    # create model in glue store
    schema = create_model_dynamically(model.json()).schema()
    table_name = schema["properties"]["event_name"]["default"]

    try:
        response = create_glue_table(GLUE_DATABASE_NAME, table_name, f'{FIREHOSE_OUTPUT_PATH}{table_name}/', schema)
    except ClientError as e:
        if e.response['Error']['Code'] == 'AlreadyExistsException':
            # TODO logging
            pass
        else:
            raise HTTPException(status_code=503, detail=f"Unknown exception {e}")
    else:
        if not response['ResponseMetadata']['HTTPStatusCode'] == 200:
            # TODO logging
            raise HTTPException(status_code=503, detail=f"Could not create glue table {table_name} in database {GLUE_DATABASE_NAME}: {response}")


    return {'model_registered': model}


# TODO add remaining types
PYDANTIC_GLUE_TYPES_MAPPING = {
    "string": "string",
    "timestamp": "timestamp",
    "number": "float",
    "integer": "int",
}


# TODO partitioning with https://docs.aws.amazon.com/athena/latest/ug/partition-projection.html
def create_glue_table(database_name, table_name, s3_path, pydantic_schema):
    client = boto3.client("glue")

    response = client.create_table(
        DatabaseName=database_name,
        TableInput={
            'Name': table_name,
            'Description': pydantic_schema["title"],
            'Owner': 'TODO',
            'StorageDescriptor': {
                'Columns': [{'Name': field_name, 'Type': PYDANTIC_GLUE_TYPES_MAPPING[props["type"]]} for field_name, props in
                            pydantic_schema["properties"].items()],
                'Location': s3_path,
                'InputFormat': 'org.apache.hadoop.mapred.TextInputFormat',
                'OutputFormat': 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat',
                'Compressed': False,
                'SerdeInfo': {
                    'SerializationLibrary': 'org.openx.data.jsonserde.JsonSerDe'
                }
            },
            'TableType': "EXTERNAL_TABLE"
        }
    )

    return response
