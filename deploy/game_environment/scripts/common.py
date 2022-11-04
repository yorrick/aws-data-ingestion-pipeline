import json
import os
from os import path, pardir
import re
import sys

deploy_dir = os.path.abspath(
    os.path.join(os.path.dirname(__file__), os.pardir, os.pardir)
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


ROOT_DIR = path.abspath(path.join(path.dirname(__file__), pardir, pardir, pardir))
BUILD_DIR = path.abspath(path.join(ROOT_DIR, "build"))
TF_WORKSPACE = os.environ.get("TF_WORKSPACE", "unknown")
AWS_REGION = os.environ["ENVIRONMENT_REGION"]
BUCKET_NAME = f"{os.environ['ARTIFACTS_BUCKET_PREFIX']}.{AWS_REGION}"
BUCKET_PATH = "artifacts"
FUNCTION_NAME = f"{TF_WORKSPACE}-telemetry"
GLUE_PARTITION_MANAGER_FUNCTION_NAME = f"{TF_WORKSPACE}-glue_partition_manager"
FUNCTION_ALIAS_NAME = "prod"
GIT_HASH = get_git_hash()
POETRY_CONTENT_HASH = get_poetry_content_hash(f"{ROOT_DIR}/poetry.lock")
LAYER_NAME = f"{POETRY_CONTENT_HASH}-telemetry_libs"
PYTHON_EXEC_PATH = subprocess_run("which python").stdout.decode("utf-8")
PYTHON_VERSION = get_python_version(f"{ROOT_DIR}/pyproject.toml")
VENV_DIR = path.abspath(
    path.join(
        PYTHON_EXEC_PATH, pardir, pardir, f"lib/python{PYTHON_VERSION}/site-packages/"
    )
)
GIT_COMMIT_HASH = "GIT_COMMIT_HASH"
LAMBDA_ALIAS_NAME = "prod"


def package_and_upload():
    version, layer_name = parse_args(sys.argv)

    app_zip_file_name = f"{BUILD_DIR}/{version}.zip"
    publish_function_layer_if_necessary(layer_name)

    # app zip file is always built
    print(f"Building and uploading app zip file {app_zip_file_name}")
    generate_version_file(version, f"{ROOT_DIR}/src/api/")
    subprocess_run(
        f"zip -g {app_zip_file_name} -r . -x 'glue/*'", cwd=f"{ROOT_DIR}/src"
    )
    run_aws_cli(
        f"aws s3 cp {app_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/",
        parse_output=False,
    )
    print(f"Built zip file {app_zip_file_name}, cleanup Git changes")
    subprocess_run(f"git restore --staged src/api/version.py")
    subprocess_run(f"git restore src/api/version.py")

    # Create partition manager zip file
    partition_manager_app_zip_file_name = f"{BUILD_DIR}/partition_manager-{version}.zip"
    print(f"Building and uploading app zip file {partition_manager_app_zip_file_name}")
    subprocess_run(
        f"zip -g {partition_manager_app_zip_file_name} -r . -x 'api/*'",
        cwd=f"{ROOT_DIR}/src",
    )
    run_aws_cli(
        f"aws s3 cp {partition_manager_app_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/",
        parse_output=False,
    )


def deploy():
    version, layer_name = parse_args(sys.argv)
    deploy_telemetry_lambda(version, layer_name)
    deploy_partition_manager_lambda(version)


def deploy_telemetry_lambda(version, layer_name):
    update_function_layer_if_necessary(FUNCTION_NAME, layer_name)
    run_aws_cli(
        f"aws lambda update-function-code --region {AWS_REGION} --function-name {FUNCTION_NAME} "
        f"--s3-bucket {BUCKET_NAME} --s3-key {BUCKET_PATH}/{version}.zip"
    )

    existing_environment_variables = run_aws_cli(
        f"aws lambda get-function-configuration --function-name {FUNCTION_NAME} --region {AWS_REGION}",
        json_extract_fn=lambda r: r["Environment"]["Variables"],
    )

    augmented_environment_variables = {
        "Variables": {
            **existing_environment_variables,
            GIT_COMMIT_HASH: version,
        }
    }
    serialized_environment_variables = json.dumps(
        augmented_environment_variables, separators=(",", ":")
    )

    run_aws_cli(
        f"aws lambda update-function-configuration --region {AWS_REGION} --function-name {FUNCTION_NAME} "
        f"--environment '{serialized_environment_variables}'"
    )

    run_aws_cli(
        f"aws lambda wait function-updated --function-name {FUNCTION_NAME} --region {AWS_REGION}"
    )
    new_version = run_aws_cli(
        f"aws lambda publish-version --function-name {FUNCTION_NAME} --region {AWS_REGION} "
        f"--description 'Git commit hash {version}'",
        lambda r: r["Version"],
    )
    run_aws_cli(
        f"aws lambda update-alias --function-name {FUNCTION_NAME} --region {AWS_REGION} --name {LAMBDA_ALIAS_NAME} "
        f"--description 'Git commit hash {version}' "
        f"--function-version {new_version}"
    )


def deploy_partition_manager_lambda(version):
    run_aws_cli(
        f"aws lambda update-function-code --region {AWS_REGION} --function-name {GLUE_PARTITION_MANAGER_FUNCTION_NAME} "
        f"--s3-bucket {BUCKET_NAME} --s3-key {BUCKET_PATH}/partition_manager-{version}.zip"
    )


def parse_args(argv):
    if len(argv) == 1:
        version = GIT_HASH
        layer_name = LAYER_NAME
    elif len(argv) == 3:
        version = argv[1]
        layer_name = argv[2]
    else:
        raise Exception()

    return version, layer_name


def publish_function_layer_if_necessary(layer_name):
    target_layer_arn = get_latest_layer_version_arn(layer_name)

    if not target_layer_arn:
        # make sure current libraries match lock file
        subprocess_run("poetry install --remove-untracked --no-dev", capture=False)

        layer_zip_file_name = f"{BUILD_DIR}/{POETRY_CONTENT_HASH}-libs.zip"
        print(
            f"Building and creating layer {layer_name} with file {layer_zip_file_name}"
        )

        subprocess_run(f"rm -rf build/python")
        target_libs_path = f"build/python/lib/python{PYTHON_VERSION}/"
        subprocess_run(f"mkdir -p {target_libs_path}")
        subprocess_run(f"cp -r {VENV_DIR} {target_libs_path}")

        subprocess_run(f"zip -r9 {layer_zip_file_name} python/", cwd="build")
        run_aws_cli(
            f"aws s3 cp {layer_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/",
            parse_output=False,
        )
        run_aws_cli(
            f"aws lambda publish-layer-version --layer-name {layer_name} --region {AWS_REGION} --compatible-runtimes python{PYTHON_VERSION} "
            f"--content S3Bucket={BUCKET_NAME},S3Key={BUCKET_PATH}/{POETRY_CONTENT_HASH}-libs.zip"
        )
    else:
        print(
            f"Layer s3://{BUCKET_NAME}/{BUCKET_PATH}/{POETRY_CONTENT_HASH}-libs.zip already exists, skipping"
        )


def update_function_layer_if_necessary(function_name, layer_name):
    current_layer_name = run_aws_cli(
        f"aws lambda get-function --region {AWS_REGION} --function-name {function_name}",
        lambda r: r["Configuration"]["Layers"][0]["Arn"].split(":")[-2],
    )

    if not current_layer_name == layer_name:
        print(
            f"Updating lambda function {function_name} to use the latest layer {layer_name}"
        )
        # update layer when necessary
        target_layer_arn = get_latest_layer_version_arn(layer_name)
        if not target_layer_arn:
            raise Exception(f"Could not find layer with name {layer_name}")
        run_aws_cli(
            f"aws lambda update-function-configuration --region {AWS_REGION} --function-name {function_name} "
            f"--layers {target_layer_arn}"
        )
        run_aws_cli(
            f"aws lambda wait function-updated --region {AWS_REGION} --function-name {function_name}"
        )
    else:
        print(
            f"No layer update to perform for function {function_name} (layer {layer_name} is already in use)"
        )


def get_latest_layer_version_arn(layer_name):
    versions = run_aws_cli(
        f"aws lambda list-layer-versions --region {AWS_REGION} --layer-name {layer_name}",
        lambda r: r["LayerVersions"],
    )

    if not versions:
        return None

    return versions[0]["LayerVersionArn"]


def generate_version_file(version, path):
    with open(f'{path.rstrip("/")}/version.py', "w", encoding="utf-8") as f:
        f.write(f'__version__="{version}"')
