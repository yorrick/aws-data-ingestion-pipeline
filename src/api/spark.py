from copy import deepcopy
from api.models import TelemetryModel


def model_to_spark_dataframe_schema(model: TelemetryModel) -> dict:
    schema = deepcopy(model.schema())

    return schema
