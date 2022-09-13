#!/usr/bin/env python3
import os
import click
import json
import sys
from functools import partial

if __name__ == "__main__":
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)

from utils import (
    run_aws_cli,
    subprocess_run,
    env_drop,
    current_aws_account,
    current_account_alias,
)


subprocess_run = partial(
    subprocess_run,
    print_fn=click.echo,
    cwd="deploy/game_account",
    capture=False,
    env=env_drop(os.environ, "TF_WORKSPACE"),
)

run_aws_cli = partial(run_aws_cli, print_fn=click.echo)


@click.group()
def tf():
    pass


@tf.command()
@click.argument("account-name")
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option(
    "--exports-only",
    is_flag=True,
    help="Use this option to generate shell exports that you can source",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def apply(account_name, terraform_backend_region, exports_only, var_file):
    bucket = f"phxlabs-{account_name}-ops"

    if exports_only:
        exports = [
            f"export ACCOUNT_NAME={account_name}",
            f"export AWS_REGION={terraform_backend_region}",
            f"export TERRAFORM_BACKEND_BUCKET={bucket}",
            f"export TF_VAR_game_account_remote_state_bucket={bucket}",
            f"export TF_VAR_terraform_backend_region={terraform_backend_region}",
            f'export ARTIFACTS_BUCKET_PREFIX="phxlabs-{account_name}-telemetry-artifacts"',
        ]
        if __name__ == "__main__":
            click.echo("\n".join(exports))
            return
        else:
            return exports

    click.echo(
        f"Setup account resources:\n"
        f'\tAccount {current_aws_account()} ({alias if (alias := current_account_alias()) else "no alias defined for this account"})\n'
        f"\tRegion  {terraform_backend_region}\n"
        f"\tBucket  {bucket}"
    )
    click.confirm("Confirm?")

    try:
        run_aws_cli(f"aws s3 ls {bucket}", parse_output=False)
    except Exception:
        click.echo(f'Create ops bucket "{bucket}" to store Terraform states')
        run_aws_cli(
            f"aws s3api create-bucket --bucket {bucket} --region {terraform_backend_region} --object-ownership BucketOwnerEnforced"
        )
        run_aws_cli(
            f"aws s3api put-public-access-block --bucket {bucket} --region {terraform_backend_region} --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
        )
        run_aws_cli(
            f"aws s3api put-bucket-versioning --bucket {bucket} --region {terraform_backend_region} --versioning-configuration Status=Enabled"
        )
        # BucketKeyEnabled: Reduce encryption costs by decreasing calls to AWS KMS for new objects in this bucket.
        encryption_config = {
            "Rules": [
                {
                    "ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "aws:kms"},
                    "BucketKeyEnabled": True,
                }
            ]
        }
        run_aws_cli(
            f"aws s3api put-bucket-encryption --bucket {bucket} --region {terraform_backend_region} --server-side-encryption-configuration {json.dumps(encryption_config, separators=(',', ':'))}"
        )
    else:
        click.echo(f"Bucket {bucket} already exists")

    click.echo(f"\n")
    subprocess_run(f"terraform init --reconfigure -backend-config=bucket={bucket}")
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    subprocess_run(
        f"terraform apply -var terraform_backend_region={terraform_backend_region} -var account_name={account_name} {var_file_option}"
    )


@tf.command()
@click.argument("account-name")
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def destroy(account_name, terraform_backend_region, var_file):
    bucket = f"phxlabs-{account_name}-ops"

    subprocess_run(f"terraform init --reconfigure -backend-config=bucket={bucket}")
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    subprocess_run(
        f"terraform destroy -var terraform_backend_region={terraform_backend_region} -var account_name={account_name} {var_file_option}"
    )

    click.echo(f"Please manually delete the bucket {bucket} in the AWS console")


if __name__ == "__main__":
    tf()
