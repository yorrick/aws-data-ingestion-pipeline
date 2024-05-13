# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
from collections import defaultdict
from dataclasses import dataclass

import boto3
from datetime import datetime, timezone
from typing import Set

# TODO test https://stackoverflow.com/questions/9002275/how-to-build-a-single-python-file-from-multiple-scripts
try:
    from ops_account.response_plans_automations.common.common import (
        wait_for_query,
        parse_latest_alarm_state_change_timestamp,
        LATEST_ALARM_STATE_CHANGE_TS_FORMAT,
    )
except ImportError:
    # this happens when running in SSM automations since the common module is simply inserted into this script
    pass


ALARM_TYPE = "unknown_extra_fields_saved"


def script_handler(events, context):
    return _get_extra_fields_logs(
        events["environment_name"],
        events["latest_alarm_state_change"],
    )


def _get_extra_fields_logs(
    environment_name,
    latest_alarm_state_change,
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

    start_time = parse_latest_alarm_state_change_timestamp(
        latest_alarm_state_change["start_time"]
    )
    end_time = parse_latest_alarm_state_change_timestamp(
        latest_alarm_state_change["end_time"]
    )

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    log_lines = wait_for_query(logs_client, query_id)
    raw_errors = [
        ExtraFieldsLogError.from_cw_insights_log_result(log_line)
        for log_line in log_lines
    ]

    counts_by_model = defaultdict(
        lambda: defaultdict(
            lambda: ExtraFieldStats(
                count=0,
                min_ingest_timestamp_utc=datetime.max.replace(tzinfo=timezone.utc),
                max_ingest_timestamp_utc=datetime.min.replace(tzinfo=timezone.utc),
            )
        )
    )

    for error in raw_errors:
        for field in error.fields:
            counts_by_model[error.model][field].count += 1
            counts_by_model[error.model][field].min_ingest_timestamp_utc = min(
                counts_by_model[error.model][field].min_ingest_timestamp_utc,
                error.ingest_timestamp_utc,
            )
            counts_by_model[error.model][field].max_ingest_timestamp_utc = max(
                counts_by_model[error.model][field].max_ingest_timestamp_utc,
                error.ingest_timestamp_utc,
            )

    return {
        "counts_by_model": json.dumps(
            {
                model: {field: stats.to_dict() for field, stats in field_counts.items()}
                for model, field_counts in counts_by_model.items()
            }
        ),
        "log_group_name": log_group_name,
    }


@dataclass
class ExtraFieldStats:
    count: int
    min_ingest_timestamp_utc: datetime
    max_ingest_timestamp_utc: datetime

    def to_dict(self):
        return {
            "count": self.count,
            "min_ingest_timestamp_utc": self.min_ingest_timestamp_utc.strftime(
                LATEST_ALARM_STATE_CHANGE_TS_FORMAT
            ),
            "max_ingest_timestamp_utc": self.max_ingest_timestamp_utc.strftime(
                LATEST_ALARM_STATE_CHANGE_TS_FORMAT
            ),
        }


@dataclass
class ExtraFieldsLogError:
    ingest_timestamp_utc: datetime
    model: str
    fields: Set[str]

    @classmethod
    def from_cw_insights_log_result(cls, log_line) -> "ExtraFieldsLogError":
        message = json.loads(log_line.message)
        ingest_timestamp_utc = datetime.strptime(
            message["ingest_timestamp"], "%Y-%m-%d %H:%M:%S.%f"
        ).replace(tzinfo=timezone.utc)

        return cls(
            ingest_timestamp_utc,
            message["model"],
            set(message["fields"]),
        )
