import os
from typing import Callable
from aws_xray_sdk.core import patch, xray_recorder
from aws_xray_sdk.core.exceptions.exceptions import SegmentNotFoundException


if os.environ.get("AWS_EXECUTION_ENV") is not None:
    libs_to_patch = ("boto3",)
    patch(libs_to_patch)


class xray_subsegment(object):
    def __init__(self, subsegment_name):
        self.subsegment_name = subsegment_name

    def __enter__(self):
        _run_if_current_segment_exists(
            lambda: xray_recorder.begin_subsegment(self.subsegment_name)
        )

    def __exit__(self, type, value, traceback):
        safe_xray_end_subsegment()


def safe_xray_begin_subsegment(subsegment_name: str) -> None:
    _run_if_current_segment_exists(
        lambda: xray_recorder.begin_subsegment(subsegment_name)
    )


def safe_xray_end_subsegment() -> None:
    _run_if_current_segment_exists(lambda: xray_recorder.end_subsegment())


def _run_if_current_segment_exists(fn: Callable[[], None]) -> None:
    try:
        xray_recorder.current_segment()
    except SegmentNotFoundException:
        # catch SegmentNotFoundException to be able to run code in local
        ...
    else:
        fn()
