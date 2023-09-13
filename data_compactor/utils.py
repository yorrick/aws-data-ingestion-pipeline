import json
import os

import boto3
import click
import docker
from os import environ
from git import Repo


DIST_DIR = "dist"
ROOT_DIR = os.path.abspath(os.path.dirname(__file__))
APP_PREFIX = "data_compactor"
DOCKER_IMAGE_NAME = "hydra-telemetry-external-integrations"
ARTIFACTS_BUCKET = "phxlabs-ops-telemetry-artifacts.us-east-1"
ARTIFACTS_PREFIX = "artifacts"
AWS_REGION = os.environ["ENVIRONMENT_REGION"]
PYTHON_VERSION = "3.10"


@click.group()
def group():
    pass


def get_git_hash(short=False) -> str:
    repo = Repo(f"{ROOT_DIR}/../")
    local_changes = bool(repo.index.diff("HEAD"))
    git_hash = repo.rev_parse("HEAD").hexsha
    return (git_hash if not short else git_hash[:7]) + (
        "-SNAPSHOT" if local_changes else ""
    )


@group.command()
@click.option("--version", default=get_git_hash(), help="Version to package")
def package(version):
    click.echo(f"Packaging {version}")

    # use docker for packaging, so we don't modify anything on the host for packaging
    # (poetry does not allow installing packages in a virtualenv of our choice, so we have to modify current virtualenv)
    client = docker.from_env()

    image = f"{environ['OPS_ACCOUNT_ID']}.dkr.ecr.{'us-east-1'}.amazonaws.com/{DOCKER_IMAGE_NAME}:{PYTHON_VERSION}"
    file_name = f"{APP_PREFIX}-{version}.zip"

    container = client.containers.run(
        image,
        volumes={
            ROOT_DIR: {"bind": "/app", "mode": "rw"},
        },
        environment={
            "PYTHON_VERSION": PYTHON_VERSION,
            "DIST_DIR": DIST_DIR,
            "FILE_NAME": file_name,
        },
        platform="linux/amd64",
        command="/app/docker-package.sh",
        detach=True,
        auto_remove=True,
    )

    for line in container.logs(stream=True):
        click.echo(line.decode("utf-8").strip())

    result = container.wait()
    if result["StatusCode"] != 0:
        raise click.ClickException("Failed to package")
    else:
        click.echo(f"App packaged: {DIST_DIR}/{file_name}")


@group.command()
@click.option("--version", default=get_git_hash(), help="Version to upload")
def upload(version):
    file_name = f"{APP_PREFIX}-{version}.zip"
    key = f"{ARTIFACTS_PREFIX}/{APP_PREFIX}/{file_name}"
    click.echo(f"Uploading {version} to s3://{ARTIFACTS_BUCKET}/{key}")

    # upload to s3 using the resource API
    s3 = boto3.resource("s3")
    s3.meta.client.upload_file(
        f"{ROOT_DIR}/{DIST_DIR}/{file_name}",
        ARTIFACTS_BUCKET,
        key,
    )


@group.command()
@click.option("--version", default=get_git_hash(), help="Version to deploy")
def deploy(version: str):
    file_name = f"{APP_PREFIX}-{version}.zip"
    key = f"{ARTIFACTS_PREFIX}/{APP_PREFIX}/{file_name}"
    function_name = f"{environ['ENVIRONMENT_NAME']}-{APP_PREFIX}"
    click.echo(
        f"Deploying {version} from s3://{ARTIFACTS_BUCKET}/{key} to lambda {function_name} in region {AWS_REGION}"
    )

    client = boto3.client("lambda", region_name=AWS_REGION)
    resp = client.update_function_code(
        FunctionName=function_name,
        S3Bucket=ARTIFACTS_BUCKET,
        S3Key=key,
    )

    click.echo(f"Deployed {version} to {resp['FunctionArn']}")


if __name__ == "__main__":
    group()
