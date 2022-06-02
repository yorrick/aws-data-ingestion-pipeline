import os
from aws_xray_sdk.core import patch, xray_recorder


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
