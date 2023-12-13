# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from os import getenv

import boto3
from datetime import datetime, timedelta, timezone
from typing import List, Tuple, Optional

MAX_XRAY_TRACES = 10
CLOUDWATCH_ALARM_SUFFIX = "telemetry_api_422_rate_internal"


def script_handler(events, context):
    account_name = events["account_name"]
    environment_name = events["environment_name"]

    errors = list(_get_422_errors(account_name, environment_name, getenv("AWS_REGION"), None, None))
    xray_traces = {trace_id for trace_id, event_name, error, build_number in errors}

    return {
        "errors": [
            json.dumps(to_dict(event_name, error, build_number))
            for trace_id, event_name, error, build_number in errors
        ],
        "xray_traces": list(xray_traces),
    }


def to_dict(event_name, error, build_number):
    return {
        "event_name": event_name,
        "error": error,
        "build_number": build_number,
    }


def _get_422_errors(
    account_name,
    environment_name,
    environment_region,
    start_time,
    end_time,
    echo_function=print,
):
    alarm_name = f"{account_name}-{environment_name}-{CLOUDWATCH_ALARM_SUFFIX}"
    cloudwatch_client = boto3.client("cloudwatch", region_name=environment_region)

    if not start_time or not end_time:
        start_time, end_time = get_last_422_errors_time_window(
            alarm_name, cloudwatch_client
        )
        echo_function(
            f"Using time window from latest alarm state: {start_time} to {end_time} UTC"
        )

    error_values = get_422_errors_count(
        alarm_name, start_time, end_time, cloudwatch_client
    )
    error_sum = int(sum(error_values))

    echo_function(
        f"Found {error_sum} 422 errors between {start_time} and {end_time} UTC"
    )

    if error_sum == 0:
        echo_function("No 422 errors found")
        return

    # get trace ids from X-Ray
    xray_client = boto3.client("xray", region_name=environment_region)
    trace_summaries = get_xray_trace_summaries(
        f"{environment_name}-telemetry", start_time, end_time, xray_client
    )
    trace_event_times = {
        trace_summary["Id"]: trace_summary["MatchedEventTime"]
        for trace_summary in trace_summaries
    }

    echo_function(
        f"Found {len(trace_summaries)} http requests/traces with 422 errors (requests are sampled by X-Ray so not all requests/errors are returned)"
    )

    traces = {
        trace["Id"]: trace
        for trace in get_traces(
            list(trace_event_times.keys())[:MAX_XRAY_TRACES], xray_client
        )
    }

    for trace_id, trace in traces.items():
        (
            api_gateway_segment_request_id,
            lambda_segment_request_id,
        ) = get_ids_from_xray_traces(trace)

        logs_client = boto3.client("logs", region_name=environment_region)
        logs = get_logs_from_cloudwatch(
            f"/aws/lambda/{environment_name}-telemetry",
            trace_id,
            api_gateway_segment_request_id,
            lambda_segment_request_id,
            trace_event_times[trace_id],
            logs_client,
        )

        for log_line in logs:
            event_name, error, build_number = get_error_from_lambda_log_line(log_line)
            if error is not None:
                # echo_function(event_name, error)
                yield trace_id, event_name, error, build_number


def get_last_422_errors_time_window(
    alarm_name: str, cloudwatch_client
) -> (datetime, datetime):
    # get last ALARM state from Cloudwatch
    state_changes_to_alarm = [
        history_item
        for history_item in cloudwatch_client.describe_alarm_history(
            AlarmName=alarm_name,
            HistoryItemType="StateUpdate",
            ScanBy="TimestampDescending",
        )["AlarmHistoryItems"]
        if history_item["HistorySummary"] == "Alarm updated from OK to ALARM"
    ]

    if not state_changes_to_alarm:
        raise ValueError(f"Alarm {alarm_name} has never been in ALARM state")

    last_state_change_to_alarm = state_changes_to_alarm[0]["Timestamp"]

    alarm_description = cloudwatch_client.describe_alarms(AlarmNames=[alarm_name])[
        "MetricAlarms"
    ][0]
    period_in_hours = (
        json.loads(alarm_description["StateReasonData"])["period"] / 60 / 60
    )

    start_time = last_state_change_to_alarm - timedelta(hours=period_in_hours * 2)
    end_time = last_state_change_to_alarm + timedelta(hours=period_in_hours * 2)

    now = datetime.utcnow().replace(tzinfo=timezone.utc)
    return start_time, min(now, end_time)


def get_422_errors_count(
    alarm_name: str, start_time: datetime, end_time: datetime, cloudwatch_client
) -> List[int]:
    alarm_description = cloudwatch_client.describe_alarms(AlarmNames=[alarm_name])[
        "MetricAlarms"
    ][0]

    response = cloudwatch_client.get_metric_data(
        # merge dicts in python 3.8
        MetricDataQueries=[
            {**metric, **{"ReturnData": True}}
            for metric in alarm_description["Metrics"]
        ],
        # MetricDataQueries=[metric | {"ReturnData": True} for metric in alarm_description["Metrics"]],
        StartTime=start_time,
        EndTime=end_time,
    )

    metrics = {metric["Id"]: metric for metric in response["MetricDataResults"]}
    values = metrics["errors_422_count"]["Values"]
    return values


def get_xray_trace_summaries(
    lambda_name: str, start_time: datetime, end_time: datetime, xray_client
) -> List[dict]:
    filter_expression = (
        f'service(id(name: "{lambda_name}" , type: "AWS::Lambda" )) '
        # f"and http.status != 201 and http.status != 200 and http.status != 403"
        f"and http.status = 207 or http.status = 422"
    )

    trace_summaries = xray_client.get_trace_summaries(
        StartTime=start_time,
        EndTime=end_time,
        TimeRangeType="Event",
        Sampling=False,
        FilterExpression=filter_expression,
    )["TraceSummaries"]

    return trace_summaries


def get_ids_from_xray_traces(trace: dict) -> Tuple[str, str]:
    segments = trace["Segments"]

    segment_details = {
        detail["origin"]: detail
        for detail in (json.loads(segment["Document"]) for segment in segments)
    }

    api_gateway_segment_request_id = segment_details["AWS::ApiGateway::Stage"]["aws"][
        "api_gateway"
    ]["request_id"]
    lambda_segment_request_id = segment_details["AWS::Lambda"]["aws"]["request_id"]

    return api_gateway_segment_request_id, lambda_segment_request_id


def get_logs_from_cloudwatch(
    log_group_name: str,
    trace_id: str,
    api_gateway_segment_request_id: str,
    lambda_segment_request_id: str,
    trace_time: datetime,
    logs_client,
):
    query_string = f'fields @log, @timestamp, @message | filter @message like "{api_gateway_segment_request_id}" or @requestId = "{lambda_segment_request_id}" or @message like "{trace_id}" | sort @timestamp, @message desc'

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        # trace time minus 1 minute to make sure we get all logs
        startTime=int((trace_time - timedelta(minutes=1)).timestamp() * 1000),
        # trace time plus 1 minute to make sure we get all logs
        endTime=int((trace_time + timedelta(minutes=1)).timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    # wait until query is done
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            break
        time.sleep(1)

    return response["results"]


def get_error_from_lambda_log_line(log_line: dict) -> Tuple[str, str, str]:
    result_fields = {field["field"]: field["value"] for field in log_line}

    try:
        message = json.loads(result_fields["@message"])
    except json.decoder.JSONDecodeError:
        return None, None, None
    else:
        if message.get("message") == "Invalid data":
            return message["data"]["event_name"], message["errors"], message["data"].get("build")
        else:
            return None, None, None


def parse_datetime(str_value: str) -> datetime:
    return datetime.strptime(str_value, "%Y-%m-%dT%H:%M:%S")


def batch_get_traces_response(trace_ids: List[str], xray_client):
    # window of 5
    for i in range(0, len(trace_ids), 5):
        yield xray_client.batch_get_traces(
            TraceIds=trace_ids[i : i + 5],
        )


def get_traces(trace_ids: List[str], xray_client):
    for response in batch_get_traces_response(trace_ids, xray_client):
        for trace in response["Traces"]:
            yield trace
