import os
from os import path, pardir
import subprocess
from os import path


def subprocess_run(command, capture=True, cwd='.'):
    result = subprocess.run(command.split(), cwd=cwd, capture_output=capture)
    if not result.returncode == 0:
        detail = result.stderr if capture else ''
        raise Exception(f'Command {command} failed: {detail}')
    return result


ROOT_DIR = path.abspath(path.join(path.dirname(__file__), pardir, pardir))
BUILD_DIR = path.abspath(path.join(ROOT_DIR, 'build'))
TF_WORKSPACE = os.environ["TF_WORKSPACE"]

print('-------------TF_WORKSPACE')
print(TF_WORKSPACE)
BUCKET_NAME = f"{TF_WORKSPACE.replace('_', '-')}-telemetry-poc"
print(TF_WORKSPACE)

BUCKET_PATH = "artifacts"
FUNCTION_NAME=f"{TF_WORKSPACE}-telemetry-poc"



GIT_HASH = subprocess_run('git rev-parse --verify HEAD').stdout.decode('utf-8').rstrip('\n')


PYTHON_EXEC_PATH=subprocess_run('which python').stdout.decode('utf-8')
PYTHON_VERSION=3.9
VENV_DIR=path.abspath(path.join(PYTHON_EXEC_PATH, pardir, pardir, f'lib/python{PYTHON_VERSION}/site-packages/'))


def package(local_zip_file_name=f"{BUILD_DIR}/{GIT_HASH}.zip"):
    print(f'Building zip file {local_zip_file_name}')
    subprocess_run(f'zip -r9 {local_zip_file_name} .', cwd=VENV_DIR)
    subprocess_run(f'zip -g {local_zip_file_name} -r .', cwd=f'{ROOT_DIR}/src')
    print(f'Built zip file {local_zip_file_name}')


def deploy(local_zip_file_name=f"{BUILD_DIR}/{GIT_HASH}.zip"):
    print('------------------------FUNCTION_NAME')
    print(FUNCTION_NAME)

    file_name = path.basename(local_zip_file_name)
    subprocess_run(f'aws s3 cp {local_zip_file_name} s3://{BUCKET_NAME}/{BUCKET_PATH}/', capture=False)
    subprocess_run(f'aws lambda update-function-code --function-name {FUNCTION_NAME} --s3-bucket {BUCKET_NAME} --s3-key {BUCKET_PATH}/{file_name}', capture=False)
