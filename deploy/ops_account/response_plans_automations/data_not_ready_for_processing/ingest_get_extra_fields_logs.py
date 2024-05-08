# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from collections import defaultdict
from dataclasses import dataclass
from os import getenv

import boto3
from datetime import datetime, timezone
from typing import Set


ALARM_TYPE = "unknown_extra_fields_saved"
TS_FORMAT = "%Y-%m-%d %H:%M:%S+00:00"


def script_handler(events, context):
    return _get_extra_fields_logs(
        events["alarm_name"],
        events["account_name"],
        events["environment_name"],
        events["latest_alarm_state_change"],
        getenv("AWS_REGION"),
    )


def _get_extra_fields_logs(
    alarm_name,
    account_name,
    environment_name,
    latest_alarm_state_change,
    environment_region,
) -> dict:
    log_group_name = f"/aws/lambda/{environment_name}-telemetry"
    logs_client = boto3.client("logs")

    query_string = f"""
    fields @timestamp, @message
    | filter levelname = "WARNING"
    | filter message = "Extra fields"
    | sort @timestamp desc
    | limit 1000
    """

    start_time = datetime.strptime(
        latest_alarm_state_change["start_time"], TS_FORMAT
    ).replace(tzinfo=timezone.utc)
    end_time = datetime.strptime(
        latest_alarm_state_change["end_time"], TS_FORMAT
    ).replace(tzinfo=timezone.utc)

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    log_lines = _wait_for_query(logs_client, query_id)["results"]
    raw_errors = [
        ExtraFieldsLogError.from_cw_insights_log_result(log_line).to_dict()
        for log_line in log_lines
    ]

    counts_by_model = defaultdict(lambda: defaultdict(int))
    for error in raw_errors:
        for field in error["fields"]:
            counts_by_model[error["model"]][field] += 1

    return {
        # "errors": [json.dumps(raw_error) for raw_error in raw_errors],
        "counts_by_model": json.dumps(
            {
                model: dict(field_counts)
                for model, field_counts in counts_by_model.items()
            }
        ),
        "log_group_name": log_group_name,
    }


@dataclass
class ExtraFieldsLogError:
    ingest_timestamp: datetime
    model: str
    fields: Set[str]

    def to_dict(self):
        return {
            "ingest_timestamp": self.ingest_timestamp.strftime(TS_FORMAT),
            "model": self.model,
            "fields": list(self.fields),
        }

    @classmethod
    def from_cw_insights_log_result(cls, log_line) -> "ExtraFieldsLogError":
        message = json.loads(log_line[1]["value"])
        # ingest_timestamp_utc = message["ingest_timestamp"].strptime(
        #     log_line[0]["value"], "%Y-%m-%d %H:%M:%S.%f"
        # )
        ingest_timestamp_utc = datetime.strptime(
            log_line[0]["value"], "%Y-%m-%d %H:%M:%S.%f"
        ).replace(tzinfo=timezone.utc)

        return cls(ingest_timestamp_utc, message["model"], set(message["fields"]))


def _wait_for_query(logs_client, query_id):
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            return response
        time.sleep(1)
