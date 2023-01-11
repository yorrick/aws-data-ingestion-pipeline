import json
import os
from os import path, pardir
import re
import sys

deploy_dir = os.path.abspath(
    os.path.join(os.path.dirname(__file__), os.pardir)
)
sys.path.insert(0, deploy_dir)


from utils import subprocess_run, run_aws_cli, get_git_hash, get_git_latest_tag


def extract_first_match(file_name, regexp):
    with open(file_name, "r", encoding="utf-8") as file:
        for line in file:
            if match := re.search(regexp, line):
                return match.group(1)
    raise ValueError(f"Cannot get {regexp} from file {file_name}")


def get_python_version(poetry_file_path):
    return extract_first_match(poetry_file_path, '^python\s+=\s+"(\d\.\d)\.."$')


def get_poetry_content_hash(lock_file_path):
    return extract_first_match(lock_file_path, '^content-hash\s+=\s+"(.+)"$')


ROOT_DIR = path.abspath(path.join(path.dirname(__file__), pardir))
BUILD_DIR = path.abspath(path.join(ROOT_DIR, "build"))
TF_WORKSPACE = os.environ.get("TF_WORKSPACE", "unknown")
AWS_REGION = os.environ["ENVIRONMENT_REGION"]
BUCKET_NAME = f"{os.environ['ARTIFACTS_BUCKET_PREFIX']}.{AWS_REGION}"
BUCKET_PATH = "artifacts/glue_partition_manager"
GLUE_PARTITION_MANAGER_FUNCTION_NAME = f"{TF_WORKSPACE}-glue_partition_manager"
GIT_HASH = get_git_hash()
PYTHON_EXEC_PATH = subprocess_run("which python").stdout.decode("utf-8")
GIT_COMMIT_HASH = "GIT_COMMIT_HASH"


def package_and_upload():
    version = parse_args(sys.argv)

    partition_manager_app_zip_file_name = f"{BUILD_DIR}/partition_manager-{version}.zip"
    print(f"Building and uploading app zip file {partition_manager_app_zip_file_name}")
    subprocess_run(
        f"zip -g {partition_manager_app_zip_file_name} -r .",
        cwd=f"{ROOT_DIR}/glue_partition_manager",
    )
    run_aws_cli(
        f"aws s3 cp {partition_manager_app_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/",
        parse_output=False,
    )


def deploy():
    version = parse_args(sys.argv)
    deploy_partition_manager_lambda(version)


def deploy_partition_manager_lambda(version):
    run_aws_cli(
        f"aws lambda update-function-code --region {AWS_REGION} --function-name {GLUE_PARTITION_MANAGER_FUNCTION_NAME} "
        f"--s3-bucket {BUCKET_NAME} --s3-key {BUCKET_PATH}/partition_manager-{version}.zip"
    )


def parse_args(argv):
    if len(argv) == 1:
        version = GIT_HASH
    elif len(argv) == 2:
        version = argv[1]
    else:
        raise Exception()

    return version


def generate_version_file(version, path):
    with open(f'{path.rstrip("/")}/version.py', "w", encoding="utf-8") as f:
        f.write(f'__version__="{version}"')
