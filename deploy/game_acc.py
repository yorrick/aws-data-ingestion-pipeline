import os
import click
import sys
from functools import partial


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from click_utils import TerraformVarType, read_tf_var_file
from utils import (
    run_aws_cli,
    subprocess_run,
    env_drop,
    current_aws_account,
    current_account_alias,
    get_ssm_parameters,
    terraform_init_command,
    OPS_S3_ACCESS_POINT_NAME,
    get_account_type_and_product_name_from_aws_account_alias,
    TerraformVariable,
    get_environment_ssm_vars,
    get_account_ssm_vars,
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


WD = "deploy/game_account"
TF_VAR_FILE = f"{WD}/variables.tf"


@tf.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option(
    "--var",
    multiple=True,
    type=TerraformVarType(TF_VAR_FILE, lambda: "/account"),
    nargs=2,
    help="Terraform variable value",
)
def apply(account_name, terraform_backend_region, var, var_file):
    bucket = f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"

    click.echo(
        f"Setup account resources:\n"
        f'\tAccount {current_aws_account()} ({alias if (alias := current_account_alias()) else "no alias defined for this account"})\n'
        f"\tRegion  {terraform_backend_region}\n"
        f"\tBucket  {bucket}"
    )

    (
        account_type,
        product_name,
    ) = get_account_type_and_product_name_from_aws_account_alias(alias)

    click.echo(f"\n")
    subprocess_run(terraform_init_command(bucket))
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    declared_vars = set(read_tf_var_file(TF_VAR_FILE).keys())

    # read variables from SSM parameter store, command line and context, then re-inject them as terraform variables
    ssm_vars = dict(
        var.to_tuple()
        for var in get_account_ssm_vars(terraform_backend_region)
        if var.name in declared_vars
    )
    command_line_vars = dict(
        TerraformVariable.from_command_line(v).to_tuple() for v in var
    )

    all_vars = ssm_vars | command_line_vars
    var_option = " ".join(
        f"--var '{var_name}={var_value}'" for var_name, var_value in all_vars.items()
    )

    subprocess_run(
        f"terraform apply --var terraform_backend_region={terraform_backend_region} "
        f"--var account_name={account_name} "
        f"--var account_type={account_type} "
        f"--var product_name={product_name} {var_file_option} {var_option}",
    )


def exports(terraform_backend_region):
    params = get_ssm_parameters(f"/account/outputs/", terraform_backend_region)
    exports_values = [
        f"export {param['Name'].split('/')[-1]}='{param['Value']}'" for param in params
    ]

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
    bucket = f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"

    subprocess_run(terraform_init_command(bucket))
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    subprocess_run(
        f"terraform destroy --var terraform_backend_region={terraform_backend_region} --var account_name={account_name} {var_file_option}"
    )

    click.echo(f"Please manually delete the bucket {bucket} in the AWS console")
