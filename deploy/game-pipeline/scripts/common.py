import json
import os
from json import JSONDecodeError
from os import path, pardir
import subprocess
import re


def subprocess_run(command, capture=True, cwd='.', raise_exception=True):
    result = subprocess.run(command.split(), cwd=cwd, capture_output=capture)
    if raise_exception and not result.returncode == 0:
        detail = result.stderr if capture else ''
        raise Exception(f'Command {command} failed: {detail}')
    return result


def extract_first_match(file_name, regexp):
    with open(file_name, 'r', encoding='utf-8') as file:
        for line in file:
            if match := re.search(regexp, line):
                return match.group(1)
    raise ValueError(f'Cannot get {regexp} from file {file_name}')


def get_python_version(poetry_file_path):
    return extract_first_match(poetry_file_path, '^python\s+=\s+"(\d\.\d)\.."$')


def get_poetry_content_hash(lock_file_path):
    return extract_first_match(lock_file_path, '^content-hash\s+=\s+"(.+)"$')


ROOT_DIR = path.abspath(path.join(path.dirname(__file__), pardir, pardir, pardir))
BUILD_DIR = path.abspath(path.join(ROOT_DIR, 'build'))
TF_WORKSPACE = os.environ["TF_WORKSPACE"]
AWS_REGION = os.environ["AWS_REGION"]
BUCKET_NAME = f"phxlabs-telemetry-artifacts"
BUCKET_PATH = "artifacts"
FUNCTION_NAME = f"{TF_WORKSPACE}-telemetry-poc"
GIT_HASH = subprocess_run('git rev-parse --verify HEAD').stdout.decode('utf-8').rstrip('\n')
POETRY_CONTENT_HASH = get_poetry_content_hash(f"{ROOT_DIR}/poetry.lock")
LAYER_NAME = f"{POETRY_CONTENT_HASH}-telemetry_poc_libs"
PYTHON_EXEC_PATH = subprocess_run('which python').stdout.decode('utf-8')
PYTHON_VERSION = get_python_version(f'{ROOT_DIR}/pyproject.toml')
VENV_DIR = path.abspath(path.join(PYTHON_EXEC_PATH, pardir, pardir, f'lib/python{PYTHON_VERSION}/site-packages/'))
# This value is defined in Terraform variables
LAMBDA_ALIAS_NAME = 'prod'
PROVISIONED_CONCURRENCY = 1


def package_and_upload():
    app_zip_file_name = f"{BUILD_DIR}/{GIT_HASH}.zip"

    publish_function_layer_if_necessary(LAYER_NAME)

    # app zip file is always built
    print(f'Building and uploading app zip file {app_zip_file_name}')
    subprocess_run(f'zip -g {app_zip_file_name} -r .', cwd=f'{ROOT_DIR}/src')
    subprocess_run(f'aws s3 cp {app_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/', capture=False)
    print(f'Built zip file {app_zip_file_name}')


def deploy():
    update_function_layer_if_necessary(FUNCTION_NAME, LAYER_NAME)
    run_aws_cli(f'aws lambda update-function-code --region {AWS_REGION} --function-name {FUNCTION_NAME} '
                   f'--s3-bucket {BUCKET_NAME} --s3-key {BUCKET_PATH}/{GIT_HASH}.zip')

    versions = run_aws_cli(f'aws lambda list-aliases --function-name {FUNCTION_NAME}',
                lambda r: {a['Name']: a['FunctionVersion'] for a in r['Aliases']})

    if LAMBDA_ALIAS_NAME not in versions:
        raise Exception(f'Could not find alias {LAMBDA_ALIAS_NAME}')

    previous_version = versions[LAMBDA_ALIAS_NAME]

    # provisioned_concurrency = \
    #     run_aws_cli(f'aws lambda get-provisioned-concurrency-config --function-name {FUNCTION_NAME} --qualifier {previous_version}',
    #                 lambda r: r['RequestedProvisionedConcurrentExecutions'])

    current_version = run_aws_cli(f'aws lambda publish-version --function-name {FUNCTION_NAME}', lambda r: r['Version'])
    print(f'Setting alias {LAMBDA_ALIAS_NAME} target to {FUNCTION_NAME}:{current_version} ')
    run_aws_cli(f'aws lambda update-alias --function-name {FUNCTION_NAME} --name {LAMBDA_ALIAS_NAME} --function-version {current_version}')

    # migrate provisioned concurrency over to new lambda
    print(f'Migrating provisioned concurrency from version {previous_version} to version {current_version}: {PROVISIONED_CONCURRENCY}')
    run_aws_cli(f'aws lambda delete-provisioned-concurrency-config --function-name {FUNCTION_NAME} --qualifier {previous_version}')
    run_aws_cli(f'aws lambda put-provisioned-concurrency-config --function-name {FUNCTION_NAME} '
                f'--qualifier {current_version} --provisioned-concurrent-executions {PROVISIONED_CONCURRENCY}')

    # f'aws lambda get-provisioned-concurrency-config --function-name phxlabs_yorrick_dev-telemetry-poc --qualifier 15'
    # f'aws lambda publish-version --function-name {FUNCTION_NAME}'


def publish_function_layer_if_necessary(layer_name):
    target_layer_arn = get_latest_layer_version_arn(layer_name)

    if not target_layer_arn:
        # make sure current libraries match lock file
        subprocess_run('poetry install --remove-untracked --no-dev', capture=False)

        layer_zip_file_name = f"{BUILD_DIR}/{POETRY_CONTENT_HASH}-libs.zip"
        print(f'Building and creating layer {layer_name} with file {layer_zip_file_name}')

        subprocess_run(f'rm -rf build/python')
        target_libs_path = f'build/python/lib/python{PYTHON_VERSION}/'
        subprocess_run(f'mkdir -p {target_libs_path}')
        subprocess_run(f'cp -r {VENV_DIR} {target_libs_path}')

        subprocess_run(f'zip -r9 {layer_zip_file_name} python/', cwd='build')
        subprocess_run(f'aws s3 cp {layer_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/', capture=False)
        subprocess_run(
            f'aws lambda publish-layer-version --layer-name {layer_name} --region {AWS_REGION} --compatible-runtimes python{PYTHON_VERSION} '
            f'--content S3Bucket={BUCKET_NAME},S3Key={BUCKET_PATH}/{POETRY_CONTENT_HASH}-libs.zip')
    else:
        print(f'Layer s3://{BUCKET_NAME}/{BUCKET_PATH}/{POETRY_CONTENT_HASH}-libs.zip already exists, skipping')


def update_function_layer_if_necessary(function_name, layer_name):
    layer_arn = \
        json.loads(subprocess_run(f'aws lambda get-function --function-name {function_name}', capture=True).stdout)[
            'Configuration']['Layers'][0]['Arn']
    current_layer_name = layer_arn.split(':')[-2]

    if not current_layer_name == layer_name:
        print(f'Updating lambda function {function_name} to use the latest layer {layer_name}')
        # update layer when necessary
        target_layer_arn = get_latest_layer_version_arn(layer_name)
        if not target_layer_arn:
            raise Exception(f'Could not find layer with name {layer_name}')
        subprocess_run(
            f'aws lambda update-function-configuration --region {AWS_REGION} --function-name {function_name} '
            f'--layers {target_layer_arn}', capture=False)
        subprocess_run(f'aws lambda wait function-updated --region {AWS_REGION} --function-name {function_name}')
    else:
        print(f'No layer update to perform for function {function_name} (layer {layer_name} is already in use)')


def get_latest_layer_version_arn(layer_name):
    versions = \
        json.loads(subprocess_run(f'aws lambda list-layer-versions --layer-name {layer_name}', capture=True).stdout)[
            'LayerVersions']

    if not versions:
        return None

    return versions[0]['LayerVersionArn']


def run_aws_cli(command: str, json_extract_fn: Callable[Dict, Any] = lambda r: r) -> Any:
    stdout = subprocess_run(command, capture=True).stdout.decode('utf-8')
    try:
        response_dict = json.loads(stdout) if stdout else {}
    except JSONDecodeError as e:
        print(f'Could not parse output {stdout} of command {command}')
        raise e

    return json_extract_fn(response_dict)
