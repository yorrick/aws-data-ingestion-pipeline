#!/usr/bin/env python3
import os

import click
import json
import sys
import re
from functools import partial
from click import ClickException
from dataclasses import dataclass
from datetime import datetime

from sso import LEGACY_ACCOUNT_ALIASES_MAPPING

if __name__ == "__main__":
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)

from utils import (
    subprocess_run,
    env_add,
    env_drop,
    no_print_fn,
    current_aws_account,
    current_account_alias, get_git_hash,
)


@click.group()
def tf():
    pass


subprocess_run = partial(
    subprocess_run, print_fn=click.echo, cwd="deploy/game_environment", capture=False
)


@tf.command()
@click.argument("environment-name")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option(
    "--exports-only",
    is_flag=True,
    help="Use this option to generate shell exports that you can source",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option("--var", "-v", multiple=True)
def apply(
    environment_name, environment_region, exports_only, var_file, var, env_variables={}
):
    no_workspace_env = env_add(env_drop(os.environ, "TF_WORKSPACE"), **env_variables)
    workspace_env = env_add(no_workspace_env, TF_WORKSPACE=environment_name)
    alias = current_account_alias()
    account = current_aws_account()

    account_type, game_name = get_account_type_and_game_name_from_aws_account_alias(alias)

    if (
        not no_workspace_env["TERRAFORM_BACKEND_BUCKET"]
        == f"phxlabs-{game_name}-{account_type}-ops"
    ):
        raise ClickException(
            f"Your current AWS credentials ({account} / {alias}) do not match the account "
            f"({no_workspace_env['TERRAFORM_BACKEND_BUCKET']}) you are trying to update. "
            f"Please update your credentials using AWS SSO, or load other environment's credentials."
        )

    subprocess_run(f"rm -f .terraform/environment", capture=True, print_fn=no_print_fn)
    subprocess_run(
        f'terraform init --reconfigure -backend-config=bucket={no_workspace_env["TERRAFORM_BACKEND_BUCKET"]}',
        env=no_workspace_env,
        capture=True,
        print_fn=no_print_fn,
    )

    workspaces = {
        raw_workspace.replace("*", "").strip()
        for raw_workspace in subprocess_run(
            f"terraform workspace list",
            capture=True,
            print_fn=no_print_fn,
            env=no_workspace_env,
        )
        .stdout.decode("utf-8")
        .split("\n")
        if raw_workspace
    }

    if exports_only:
        if environment_name not in workspaces:
            raise ClickException(
                f"Environment {environment_name} does not exist in account {account}"
            )

        outputs = json.loads(
            subprocess_run(
                "terraform output -json",
                capture=True,
                print_fn=no_print_fn,
                env=workspace_env,
            )
            .stdout.decode("utf-8")
            .rstrip("\n")
        )
        exports = [f"export ENVIRONMENT_NAME={environment_name}"] + [
            f'export {name.upper()}="{props["value"]}"'
            for name, props in outputs.items()
        ]

        if __name__ == "__main__":
            click.echo("\n".join(exports))
            return
        else:
            return exports

    click.echo(
        f"Setup environment resources using :\n"
        f'\tAccount  {account} ({alias or "no alias defined for this account"})\n'
        f"\tRegion   {environment_region}\n"
        f"\tEnvironment {environment_name}"
    )

    if environment_name not in workspaces:
        subprocess_run(f"terraform workspace new {environment_name}", env=no_workspace_env)

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    var_option = " ".join(f"--var {v}" for v in var)
    apply_info = ApplyInfo.current()
    apply_info_vars = " ".join(f"--var {k}={v}" for k, v in apply_info.tf_vars().items())

    subprocess_run(
        f"terraform apply --var environment_region={environment_region} "
        f"--var environment_name={environment_name} {var_file_option} {var_option} {apply_info_vars}",
        env=workspace_env,
    )


def get_account_type_and_game_name_from_aws_account_alias(alias):
    if alias in LEGACY_ACCOUNT_ALIASES_MAPPING:
        return LEGACY_ACCOUNT_ALIASES_MAPPING[alias]
    elif match := re.search(r"phxlabs\-insights\-(?P<game>.+)\-(?P<account_type>.+)", alias):
        return match.group("account_type"), match.group("game")
    else:
        raise ClickException(f"Unknown AWS account alias pattern {alias}")


@dataclass
class ApplyInfo:
    timestamp: datetime
    username: str
    git_commit_hash: str

    @classmethod
    def current(cls):
        return cls(
            timestamp=datetime.utcnow(),
            username=os.environ["USER"],
            git_commit_hash=get_git_hash(),
        )

    def tf_vars(self):
        return {
            "apply_utc_timestamp": self.timestamp.isoformat(),
            "apply_username": self.username,
            "apply_git_commit_hash": self.git_commit_hash,
        }


@tf.command()
@click.argument("environment-name")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
def destroy(environment_name, environment_region):
    # TODO find out how to deal with lambda service that takes forever to delete ENIs: experience tells it takes between 10 to 45 minutes,
    # as long as the ENIs are not deleted, subnets cannot be deleted
    # see https://github.com/hashicorp/terraform-provider-aws/issues/10329
    # TODO check that s3 bucket is empty: https://docs.aws.amazon.com/AmazonS3/latest/userguide/empty-bucket.html
    # TODO check that glue database is empty

    workspace_env = env_add(os.environ, TF_WORKSPACE=environment_name)
    no_workspace_env = env_drop(workspace_env, "TF_WORKSPACE")

    subprocess_run(
        f"terraform destroy -var environment_region={environment_region}", env=workspace_env
    )

    subprocess_run(f"terraform workspace select default", env=no_workspace_env)
    subprocess_run(f"terraform workspace delete {environment_name}", env=no_workspace_env)


if __name__ == "__main__":
    tf()
