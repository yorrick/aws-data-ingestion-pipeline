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
    current_account_alias, get_ssm_parameters, create_ops_bucket, MASTER_ACCOUNT_NAME,
)

from sso import get_account_info


subprocess_run = partial(
    subprocess_run,
    print_fn=click.echo,
    cwd="deploy/master_account",
    capture=False,
    env=env_drop(os.environ, "TF_WORKSPACE"),
)

run_aws_cli = partial(run_aws_cli, print_fn=click.echo)


OPS_BUCKET = f"phxlabs-{MASTER_ACCOUNT_NAME}-ops"


@click.group()
def tf():
    pass


@tf.command()
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def apply(terraform_backend_region, var_file):
    click.echo(
        f"Setup account resources:\n"
        f'\tAccount {current_aws_account()} ({alias if (alias := current_account_alias()) else "no alias defined for this account"})\n'
        f"\tRegion  {terraform_backend_region}\n"
        f"\tBucket  {OPS_BUCKET}"
    )
    click.confirm("Confirm?")

    create_ops_bucket(OPS_BUCKET, terraform_backend_region, print_fn=click.echo)

    click.echo(f"\n")
    subprocess_run(f"terraform init --reconfigure -backend-config=bucket={OPS_BUCKET}")
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    subprocess_run(
        f"terraform apply -var terraform_backend_region={terraform_backend_region} -var account_name={MASTER_ACCOUNT_NAME} {var_file_option}"
    )


@tf.command()
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
def exports(terraform_backend_region):
    params = get_ssm_parameters(f"/account/outputs/", terraform_backend_region)
    exports_values = [f"export {param['Name'].split('/')[-1]}={param['Value']}" for param in params]

    if __name__ == "__main__":
        click.echo("\n".join(exports_values))
        return
    else:
        return exports_values


@tf.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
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
