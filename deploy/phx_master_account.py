#!/usr/bin/env python3
import os
import click
import json
import time
import tempfile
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
    get_ssm_parameters,
    create_ops_bucket,
    MASTER_ACCOUNT_NAME,
    no_print_fn,
    terraform_init_command,
)


subprocess_run = partial(
    subprocess_run,
    print_fn=click.echo,
    cwd="deploy/master_account",
    capture=False,
    env=env_drop(os.environ, "TF_WORKSPACE"),
)

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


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
    subprocess_run(terraform_init_command(OPS_BUCKET))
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
    exports_values = [
        f"export {param['Name'].split('/')[-1]}={param['Value']}" for param in params
    ]

    if __name__ == "__main__":
        click.echo("\n".join(exports_values))
        return
    else:
        return exports_values


@tf.command()
@click.argument("master-account-hosted-zone-id", envvar="MASTER_ACCOUNT_HOSTED_ZONE_ID")
@click.argument("hosted-zone-name-servers", envvar="HOSTED_ZONE_NAME_SERVERS")
@click.argument("hosted-zone-name", envvar="HOSTED_ZONE_NAME")
def create_ns_records_for_game_environment(
    master_account_hosted_zone_id, hosted_zone_name_servers, hosted_zone_name
):
    name_servers = [c.strip() for c in hosted_zone_name_servers.split(",")]

    master_account_hosted_zone_name = run_aws_cli(
        f"aws route53 get-hosted-zone --id {master_account_hosted_zone_id}",
        lambda r: r["HostedZone"]["Name"],
    )

    if not click.confirm(
        f"Create NS records for game environment '{hosted_zone_name}' "
        f"({', '.join(name_servers)}) in hosted zone "
        f"'{master_account_hosted_zone_name}'?"
    ):
        return

    change_dict = {
        "Comment": f"Create NS records for hosted zone {hosted_zone_name}",
        "Changes": [
            {
                "Action": "CREATE",
                "ResourceRecordSet": {
                    "Name": hosted_zone_name,
                    "Type": "NS",
                    "TTL": 86400,
                    "ResourceRecords": [{"Value": ns} for ns in name_servers],
                },
            }
        ],
    }

    with tempfile.NamedTemporaryFile(delete=False, suffix=".json") as tmp_file:
        change_string = json.dumps(change_dict, indent=4)
        click.echo(change_string)
        tmp_file.write(change_string.encode("utf-8"))
        file_path = os.path.abspath(tmp_file.name)

    change_id = run_aws_cli(
        f"aws route53 change-resource-record-sets --hosted-zone-id {master_account_hosted_zone_id} "
        f"--change-batch file://{file_path}",
        lambda r: r["ChangeInfo"]["Id"],
    )

    change_status = ""
    while change_status != "INSYNC":
        change_status = run_aws_cli(
            f"aws route53 get-change --id {change_id}",
            lambda r: r["ChangeInfo"]["Status"],
        )
        click.echo(f"NS record propagation: {change_status}")
        if change_status == "INSYNC":
            break
        else:
            time.sleep(5)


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

    subprocess_run(terraform_init_command(bucket))
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    subprocess_run(
        f"terraform destroy -var terraform_backend_region={terraform_backend_region} -var account_name={account_name} {var_file_option}"
    )

    click.echo(f"Please manually delete the bucket {bucket} in the AWS console")


if __name__ == "__main__":
    tf()
