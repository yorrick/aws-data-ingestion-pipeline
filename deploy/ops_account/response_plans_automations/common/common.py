import time
from datetime import datetime, timezone


LATEST_ALARM_STATE_CHANGE_TS_FORMAT = "%Y-%m-%d %H:%M:%S+00:00"


class DotDict(dict):
    """dot.notation access to dictionary attributes"""

    __getattr__ = dict.get
    __setattr__ = dict.__setitem__
    __delattr__ = dict.__delitem__


def wait_for_query(logs_client, query_id):
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            return [
                DotDict({field["field"][1:]: field["value"] for field in result})
                for result in response["results"]
            ]
        time.sleep(1)


def parse_latest_alarm_state_change_timestamp(string_ts: str):
    return datetime.strptime(string_ts, LATEST_ALARM_STATE_CHANGE_TS_FORMAT).replace(
        tzinfo=timezone.utc
    )
