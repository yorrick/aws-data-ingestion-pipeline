#!/usr/bin/env python3
import os
import click
import json
import sys

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir, os.pardir))
sys.path.insert(0, deploy_dir)

from utils import run_aws_cli, subprocess_run, env_drop


@click.command()
@click.argument('account-name')
@click.option('--terraform-backend-region', default='us-east-1', help='Region where the Terraform states will be stored')
@click.option('--exports-only', is_flag=True, help='Use this option to generate shell exports that you can source')
@click.option('--var-file', help='Terraform var file', type=click.Path(exists=True))
def setup(account_name, terraform_backend_region, exports_only, var_file):
    bucket = f"phxlabs-{account_name}-ops"

    if exports_only:
        click.echo(f'export AWS_REGION={terraform_backend_region}')
        click.echo(f'export TERRAFORM_BACKEND_BUCKET={bucket}')
        click.echo(f'export TF_VAR_game_account_remote_state_bucket={bucket}')
        click.echo(f'export TF_VAR_terraform_backend_region={terraform_backend_region}')
        click.echo(f'export ARTIFACTS_BUCKET_PREFIX="phxlabs-{account_name}-telemetry-artifacts"')
        return

    click.echo(f'Setup account resources in "{terraform_backend_region}" region\n')

    try:
        run_aws_cli(f'aws s3 ls {bucket}', parse_output=False)
    except Exception:
        click.echo(f'Create ops bucket "{bucket}" to store Terraform states')
        run_aws_cli(f'aws s3api create-bucket --bucket {bucket} --region {terraform_backend_region} --object-ownership BucketOwnerEnforced')
        run_aws_cli(f"aws s3api put-public-access-block --bucket {bucket} --region {terraform_backend_region} --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true")
        run_aws_cli(f'aws s3api put-bucket-versioning --bucket {bucket} --region {terraform_backend_region} --versioning-configuration Status=Enabled')
        # BucketKeyEnabled: Reduce encryption costs by decreasing calls to AWS KMS for new objects in this bucket.
        encryption_config = {"Rules": [{"ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "aws:kms"}, "BucketKeyEnabled": True}]}
        run_aws_cli(f"aws s3api put-bucket-encryption --bucket {bucket} --region {terraform_backend_region} --server-side-encryption-configuration {json.dumps(encryption_config, separators=(',', ':'))}")
    else:
        click.echo(f'Bucket {bucket} already exists')

    click.echo(f'\n')
    subprocess_run(f'terraform init --reconfigure -backend-config=bucket={bucket}', cwd='deploy/game_account',
                   capture=False, env=env_drop('TF_WORKSPACE'))
    var_file_option = f'--var-file {os.path.abspath(var_file)}' if var_file else ''
    subprocess_run(f'terraform apply -var terraform_backend_region={terraform_backend_region} {var_file_option}',
                   cwd='deploy/game_account',
                   capture=False, env=env_drop('TF_WORKSPACE'))


if __name__ == '__main__':
    setup()
