import os
from dataclasses import dataclass
from typing import Dict, Any, Optional, Union

from aws_xray_sdk.core import patch, xray_recorder
from starlette.requests import Request


def is_running_in_aws() -> bool:
    return os.environ.get("AWS_EXECUTION_ENV") is not None


if is_running_in_aws():
    libs_to_patch = ("boto3",)
    patch(libs_to_patch)


class xray_subsegment(object):
    def __init__(self, subsegment_name):
        self.in_aws = is_running_in_aws()
        self.subsegment_name = subsegment_name

    def __enter__(self):
        if self.in_aws:
            xray_recorder.begin_subsegment(self.subsegment_name)
            xray_recorder.put_annotation("subsegment_name", self.subsegment_name)

    def __exit__(self, type, value, traceback):
        if self.in_aws:
            xray_recorder.end_subsegment()


@dataclass
class XRayContext:
    aws_request_id: Optional[str]
    xray_trace_id: Optional[str]
    xray_sampled: bool

    def to_dict(self) -> Dict[str, Any]:
        return {
            "aws_request_id": self.aws_request_id,
            "xray_trace_id": self.xray_trace_id,
            "xray_sampled": self.xray_sampled,
        }

    @classmethod
    def from_request(cls, request: Request) -> "XRayContext":
        parsed_xray_trace_id = parse_xray_trace_id(os.environ.get("_X_AMZN_TRACE_ID"))

        return XRayContext(
            aws_request_id=(
                request.scope["aws.context"].aws_request_id
                if "aws.context" in request.scope
                else None
            ),
            xray_trace_id=parsed_xray_trace_id.get(
                "Root"
            ),
            xray_sampled=parsed_xray_trace_id.get(
                "Sampled", False
            ),
        )


def parse_xray_trace_id(raw_context: Optional[str]) -> Dict[str, Union[str, Any]]:
    context: Dict[str, Union[str, Any]] = {}

    if raw_context is None:
        return context

    # Root=1-629e1b76-3899e68822086cea345c9ccc;Parent=6c2ad2391780c04e;Sampled=1
    for root_part in raw_context.split(";"):
        parts = root_part.split("=")
        if len(parts) == 2:
            context[parts[0]] = parts[1]

    if "Sampled" in context:
        context["Sampled"] = context["Sampled"] == "1"

    return context
