import time
import json
from typing import Dict, Tuple

from api.xray import is_running_in_aws, XRayContext


class MetricsSender(object):
    def send_metric(self, metrics: Dict[str, Tuple[float, str]]):
        raise NotImplementedError()

    @classmethod
    def from_environment(
        cls, function_name: str, xray_context: XRayContext
    ):
        if is_running_in_aws():
            return CWEmbeddedMetricsSender(
                function_name,
                xray_context.aws_request_id,
                xray_context.xray_trace_id,
                xray_context.xray_sampled,
            )
        else:
            return NoOpMetricsSender()


class NoOpMetricsSender(MetricsSender):
    def send_metric(self, metrics: Dict[str, Tuple[float, str]]):
        pass


# https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Embedded_Metric_Format_Specification.html
# super simplified version of https://github.com/awslabs/aws-embedded-metrics-python
class CWEmbeddedMetricsSender(MetricsSender):
    def __init__(self, function_name: str, aws_request_id: str, xray_trace_id: str, xray_sampled: bool):
        self.function_name = function_name
        self.aws_request_id = aws_request_id
        self.xray_trace_id = xray_trace_id
        self.xray_sampled = xray_sampled

    def send_metric(self, metrics: Dict[str, Tuple[float, str]]):
        current_epoch_utc = time.time_ns() // 1_000_000

        payload = {
            "_aws": {
                "Timestamp": current_epoch_utc,
                "CloudWatchMetrics": [
                    {
                        "Namespace": "HydraSkynet/TelemetryIngest",
                        "Dimensions": [["FunctionName"]],
                        "Metrics": [
                            {"Name": name, "Unit": unit, "StorageResolution": 60}
                            for name, (value, unit) in metrics.items()
                        ],
                    }
                ],
            },
            "FunctionName": self.function_name,
            "aws_request_id": self.aws_request_id,
            "xray_trace_id": self.xray_trace_id,
            "xray_sampled": self.xray_sampled,
        } | metrics

        print(json.dumps(payload, separators=(",", ":")))
