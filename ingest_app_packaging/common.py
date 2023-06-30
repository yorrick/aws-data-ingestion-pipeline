import json
import os
from os import path, pardir
import re
import sys

import docker

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)


from utils import (
    subprocess_run,
    run_aws_cli,
    get_git_hash,
    get_git_latest_tag,
    get_git_branch,
    get_formatted_utc_timestamp,
)


def extract_first_match(file_name, regexp):
    with open(file_name, "r", encoding="utf-8") as file:
        for line in file:
            if match := re.search(regexp, line):
                return match.group(1)
    raise ValueError(f"Cannot get {regexp} from file {file_name}")


def get_python_version(poetry_file_path):
    return extract_first_match(poetry_file_path, '^python\s+=\s+"(\d\.\d)\.."$')


CURRENT_DIR = path.abspath(path.dirname(__file__))
ROOT_DIR = path.abspath(path.join(path.dirname(__file__), pardir))
BUILD_DIR = path.abspath(path.join(ROOT_DIR, "build"))
TF_WORKSPACE = os.environ.get("TF_WORKSPACE", "unknown")
AWS_REGION = os.environ["ENVIRONMENT_REGION"]
ORG_ID = os.environ.get("ORG_ID")
BUCKET_NAME = f"{os.environ['ARTIFACTS_BUCKET_PREFIX']}.{AWS_REGION}"
BUCKET_PATH = "artifacts/ingest_app"
FUNCTION_NAME = f"{TF_WORKSPACE}-telemetry"
INGEST_APP_INFO = f"/environment/{TF_WORKSPACE}/INGEST_APP_INFO"
FUNCTION_ALIAS_NAME = "prod"
GIT_HASH = get_git_hash()
PYTHON_EXEC_PATH = subprocess_run("which python").stdout.decode("utf-8")
PYTHON_VERSION = get_python_version(f"{ROOT_DIR}/pyproject.toml")
DIST_DIR = "dist"
# VENV_DIR = f"/root/.cache/pypoetry/virtualenvs/telemetry-*-py{PYTHON_VERSION}/lib/python{PYTHON_VERSION}/site-packages/"
GIT_COMMIT_HASH = "GIT_COMMIT_HASH"
LAMBDA_ALIAS_NAME = "prod"
USERNAME = os.getenv("GITHUB_USERNAME") or os.environ["USER"]


def package_and_upload():
    version = parse_args(sys.argv)
    poetry_content_hash = get_poetry_content_hash(f"{ROOT_DIR}/poetry.lock")
    layer_name = f"{poetry_content_hash}-telemetry_libs"

    app_zip_file_name = f"{BUILD_DIR}/{version}.zip"
    layer_version_arn = publish_function_layer_if_necessary(layer_name)

    # app zip file is always built
    print(f"Building and uploading app zip file {app_zip_file_name}")
    generate_version_file(version, f"{ROOT_DIR}/ingest_app_src/api/")
    subprocess_run(f"zip -g {app_zip_file_name} -r .", cwd=f"{ROOT_DIR}/ingest_app_src")

    # links the app zip file to the layer it should be deployed with
    lambda_zip_metadata = {
        "layer_name": layer_name,
        "layer_version_arn": layer_version_arn,
    }
    run_aws_cli(
        f"aws s3 cp {app_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/ --metadata '{json.dumps(lambda_zip_metadata)}'",
        parse_output=False,
    )

    print(f"Built zip file {app_zip_file_name}, cleanup Git changes")
    subprocess_run(f"git restore --staged ingest_app_src/api/version.py")
    subprocess_run(f"git restore ingest_app_src/api/version.py")


def deploy():
    version = parse_args(sys.argv)
    target_layer_version_arn = run_aws_cli(
        f"aws s3api head-object --bucket {BUCKET_NAME} --key {BUCKET_PATH}/{version}.zip",
        json_extract_fn=lambda r: r["Metadata"]["layer_version_arn"],
    )
    deploy_telemetry_lambda(version, target_layer_version_arn)


def deploy_telemetry_lambda(version, target_layer_version_arn):
    update_function_layer_if_necessary(FUNCTION_NAME, target_layer_version_arn)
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

    ingest_app_info = {
        "Ingest App": {
            "version": shorten_version(version),
            "latest_tag": get_git_latest_tag(),
            "branch": get_git_branch(),
            "utc_at": get_formatted_utc_timestamp(),
            "username": USERNAME,
        }
    }

    run_aws_cli(
        f"aws secretsmanager put-secret-value --secret-id {INGEST_APP_INFO} "
        f"--secret-string '{json.dumps(ingest_app_info, separators=(',', ':'))}' --region {AWS_REGION} "
    )


def shorten_version(version):
    if "-" in version:
        parts = version.split("-")
        return f"{parts[0][:7]}-{parts[1]}"
    else:
        return version[:7]


def parse_args(argv):
    if len(argv) == 1:
        version = GIT_HASH
    elif len(argv) == 2:
        version = argv[1]
    else:
        raise Exception()

    return version


def publish_function_layer_if_necessary(layer_name):
    """
    Publish a new function layer if the poetry.lock file has changed since the last layer was published.
    Each layer has a single version, and the layer name is <poetry-hash>-telemetry_libs.

    WARNING: Lambda layer is going to be published in the current AWS account; which means in CI/CD ops account will be used, while game account
    will be used if you run this in the context of a game account.
    Cross account layer publishing might be possible, but we have not found a way to associate resource permissions to a layer, only to layer versions
    (which means we cannot use PublishLayerVersion and ListLayerVersions actions).
    """
    layer_version_arn = get_latest_layer_version_arn(layer_name)
    # TODO remove this
    layer_version_arn = None

    if layer_version_arn is None:
        image = f"{os.environ['OPS_ACCOUNT_ID']}.dkr.ecr.{AWS_REGION}.amazonaws.com/ingest-app-packaging:{PYTHON_VERSION}"
        # subprocess_run(f"docker run --rm --platform linux/amd64 --volume $PWD:/app {image} ")

        print("================================")
        print(image)


        # use docker for packaging so we don't modify anything on the host for packaging
        # (poetry does not allow installing packages in a virtualenv of our choice so we have to modify current virtualenv)
        client = docker.from_env()
        # client = docker.DockerClient(
        #     # base_url="unix:///var/run/docker.sock",
        #     # base_url="tcp://127.0.0.1:1234",
        #     # base_url="localhost:2376",
        #     version="auto",
        #     # tls=True
        # )

        file_name = f"{layer_name}.zip"

        container = client.containers.run(
            image,
            volumes={
                CURRENT_DIR: {"bind": "/app", "mode": "rw"},
            },
            mounts=[
                docker.types.Mount(
                    type="bind",
                    source=f"{ROOT_DIR}/pyproject.toml",
                    target="/app/pyproject.toml",
                    read_only=True,
                ),
            ],
            environment={
                "PYTHON_VERSION": PYTHON_VERSION,
                "DIST_DIR": DIST_DIR,
                "FILE_NAME": file_name,
            },
            platform="linux/amd64",
            command="/app/docker-package-lambda-layer.sh",
            detach=True,
            auto_remove=True,
        )

        for line in container.logs(stream=True):
            print(line.decode("utf-8").strip())

        result = container.wait()
        if result["StatusCode"] != 0:
            raise Exception("Failed to package")
        else:
            print(f"App packaged: {DIST_DIR}/{file_name}")


        # # make sure current libraries match lock file
        # subprocess_run("poetry install --sync --only main", capture=False)



        # Packaging cryptography is tricky in AWS Lambda unfortunately
        # target manylinux2014_x86_64 which is the architecture we use in AWS Lambda
        # https://github.com/pyca/cryptography/issues/6391
        # https://github.com/pyca/cryptography/issues?q=is%3Aissue+lambda
        # poetry does not support only-binary option so we need to use pip directly
        # TODO do not hardcode virtualenv path
        # TODO do not hardcode cryptography version
        # TODO this might not be necessary anymore with the new AWS Lambda container we use for builds
        # subprocess_run("""pip install cryptography=="41.0.1" --platform "manylinux2014_x86_64" --only-binary ":all:" --upgrade --target /root/.cache/pypoetry/virtualenvs/telemetry-9TtSrW0h-py3.9/lib/python3.9/site-packages/""", capture=False)


        # layer_zip_file_name = f"{BUILD_DIR}/{layer_name}.zip"
        # print(
        #     f"Building and creating layer {layer_name} with file {layer_zip_file_name}"
        # )
        #
        # subprocess_run(f"rm -rf build/python")
        # target_libs_path = f"build/python/lib/python{PYTHON_VERSION}/"
        # subprocess_run(f"mkdir -p {target_libs_path}")
        # subprocess_run(f"cp -r {VENV_DIR} {target_libs_path}")
        #
        # subprocess_run(f"zip -r9 {layer_zip_file_name} python/", cwd="build")


        run_aws_cli(
            f"aws s3 cp {layer_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/",
            parse_output=False,
        )
        publish_layer_result = run_aws_cli(
            f"aws lambda publish-layer-version --layer-name {layer_name} --region {AWS_REGION} --compatible-runtimes python{PYTHON_VERSION} "
            f"--content S3Bucket={BUCKET_NAME},S3Key={BUCKET_PATH}/{layer_name}.zip"
        )

        run_aws_cli(
            f"aws lambda add-layer-version-permission --layer-name {layer_name} --version-number {publish_layer_result['Version']} --principal '*' --organization-id {ORG_ID} --action lambda:GetLayerVersion --statement-id organization-access"
        )

        return publish_layer_result["LayerVersionArn"]
    else:
        print(f"Layer {layer_name} ({layer_version_arn}) already exists, skipping")
        return layer_version_arn


def update_function_layer_if_necessary(function_name, target_layer_version_arn):
    current_layers = run_aws_cli(
        f"aws lambda get-function --region {AWS_REGION} --function-name {function_name}",
        lambda r: [layer["Arn"] for layer in r["Configuration"]["Layers"]],
    )

    is_telemetry_libs_layer = lambda layer: "-telemetry_libs:" in layer
    telemetry_libs_layer = [layer for layer in current_layers if is_telemetry_libs_layer(layer)]
    other_layers = [layer for layer in current_layers if not is_telemetry_libs_layer(layer)]

    if not len(telemetry_libs_layer) == 1:
        raise Exception(f"Unexpected number of telemetry_libs layers {telemetry_libs_layer}")
    current_layer_version_arn = telemetry_libs_layer[0]

    if not current_layer_version_arn == target_layer_version_arn:
        print(
            f"Updating lambda function {function_name} to use layer version {target_layer_version_arn} (current version is {current_layer_version_arn})"
        )
        new_layers = ' '.join([target_layer_version_arn] + other_layers)
        run_aws_cli(
            f"aws lambda update-function-configuration --region {AWS_REGION} --function-name {function_name} "
            f"--layers {new_layers}"
        )
        run_aws_cli(
            f"aws lambda wait function-updated --region {AWS_REGION} --function-name {function_name}"
        )
    else:
        print(
            f"No layer update to perform for function {function_name} (layer {target_layer_version_arn} is already in use)"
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


def get_poetry_content_hash(lock_file_path):
    return extract_first_match(lock_file_path, '^content-hash\s+=\s+"(.+)"$')
