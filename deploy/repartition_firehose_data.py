#!/usr/bin/env python3
import json
import sys
import os
from collections import defaultdict
from os.path import basename, dirname

import click
from datetime import datetime


TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"
ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
OUTPUT_DIR = f"{ROOT_DIR}/tmp/repartitioned-data/"
DO_NOT_CONSIDER_EVENTS_NEWER_THAN = "2023-09-14 17:21:46.990554"


class DefaultDict(defaultdict):
    def __missing__(self, key):
        return self.default_factory(key)


def open_file(file_path):
    os.makedirs(os.path.dirname(file_path), exist_ok=True)
    return open(file_path, "a+", encoding="utf-8")


@click.group()
def group():
    pass


@group.command()
@click.argument(
    "file_path",
    type=click.File('r'),
    default=sys.stdin
)
@click.option(
    "--by",
    default="ingest_timestamp",
    type=click.Choice(["timestamp", "ingest_timestamp"])
)
@click.option(
    "--mode",
    default="a",
    type=click.Choice(["w", "a"])
)
@click.argument("output_dir")
def partition_events(file_path, output_dir, by, mode):
    output_dir = output_dir.rstrip("/") + "/"
    if mode == "w":
        os.makedirs(os.path.dirname(output_dir), exist_ok=False)
    partitioned_files = DefaultDict(open_file)

    checkpoint_file_path = f"{dirname(file_path.name)}/.{basename(file_path.name)}.checkpoint"

    with open(checkpoint_file_path, mode, encoding="utf-8") as checkpoint_file:
        try:
            with file_path as f:
                for index, line in enumerate(f):
                    event = json.loads(line.rstrip("\n"))

                    if event[by] >= DO_NOT_CONSIDER_EVENTS_NEWER_THAN:
                        continue

                    ts = datetime.strptime(event[by], TIMESTAMP_FORMAT)

                    day = ts.strftime("%Y-%m-%d")
                    hour = ts.strftime("%H")
                    version = event["version"]
                    event_name = event["event_name"]

                    file_path = f"{output_dir}{event_name}/{version}/day={day}/hour={hour}/migrated-from-old-firehose.jsonl"
                    partitioned_files[file_path].write(json.dumps(event, separators=(",", ":")) + "\n")
                    print("Processed event #{}".format(index + 1), end='\r')
        except Exception as e:
            print(f"Error while processing event #{index + 1}: {e}")
            raise e
        finally:
            for f in partitioned_files.values():
                f.close()
            checkpoint_file.write(str(index + 1))


@group.command()
@click.argument(
    "file_names_path",
    type=click.File('r'),
)
def gzip_files_commands(file_names_path):
    with file_names_path as f:
        for index, file_name in enumerate(f):
            file_name = file_name.rstrip("\n")
            target_file_name = f"{file_name}.gz"
            if not os.path.isfile(target_file_name):
                print(f"gzip -c '{file_name}' > '{target_file_name}'")


if __name__ == "__main__":
    group()
