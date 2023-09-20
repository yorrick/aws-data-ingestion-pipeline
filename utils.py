# WARNING there should not be any non standard imports in this file since it's used by the CI/CD scripts
from dataclasses import dataclass
from datetime import datetime
from json import JSONDecodeError
import subprocess
from typing import Callable, Any, Dict, List, Set, Tuple
import os
import sys
import inspect
import re
from pathlib import Path
from configparser import ConfigParser
import json


OPS_S3_ACCESS_POINT_NAME = "ops"


def no_print_fn(value):
    pass


def stderr_print(value):
    print(value, file=sys.stderr)


def run_aws_cli(
    command: str,
    json_extract_fn: Callable[[Dict], Any] = lambda r: r,
    parse_output=True,
    print_fn: Callable = print,
    env=None,
) -> Any:
    try:
        stdout = subprocess_run(
            command, capture=True, print_fn=print_fn, env=env
        ).stdout.decode("utf-8")
    except Exception as e:
        raise AWSCliError(e)

    if not parse_output:
        return stdout

    try:
        response_dict = json.loads(stdout) if stdout else {}
    except JSONDecodeError as e:
        print_fn(f'Could not parse "{stdout}" as json')
        raise AWSCliError(f'Could not parse "{stdout}" as json') from e

    try:
        return json_extract_fn(response_dict)
    except KeyError as e:
        print_fn(
            f'Could not extract "{inspect.getsource(json_extract_fn)}" from "{stdout}"'
        )
        raise AWSCliError(
            f'Could not extract "{inspect.getsource(json_extract_fn)}" from "{stdout}"'
        ) from e


def subprocess_run(
    command, capture=True, cwd=".", raise_exception=True, env=None, print_fn=print
):
    print_fn(command)

    kwargs = {
        "cwd": cwd,
        "capture_output": capture,
    }

    if env is not None:
        kwargs["env"] = env

    result = subprocess.run(command, shell=True, **kwargs)

    if raise_exception and not result.returncode == 0:
        detail = result.stderr.decode("utf-8") if capture else ""
        raise Exception(f'Command "{command}" failed: {detail}')
    return result


class AWSCliError(Exception):
    def __init__(self, message):
        self.message = message

    def __str__(self):
        return repr(self.message)


def env_drop(env, *variables):
    env = env.copy()
    for var in variables:
        if var in env:
            env.pop(var)

    return env


def env_add(env, **variables):
    env = env.copy()

    for var, value in variables.items():
        env[var] = value

    return env


def current_aws_account() -> str:
    return run_aws_cli(
        "aws sts get-caller-identity", lambda r: r["Account"], print_fn=no_print_fn
    )


def current_account_alias() -> str:
    aliases = run_aws_cli(
        f"aws iam list-account-aliases",
        lambda r: r["AccountAliases"],
        print_fn=no_print_fn,
    )
    return aliases[0] if aliases else None


def get_git_latest_tag():
    try:
        return (
            subprocess_run(
                "git describe --abbrev=0 --tags", capture=True, print_fn=no_print_fn
            )
            .stdout.decode("utf-8")
            .rstrip("\n")
        )
    except Exception:
        return None


def get_git_branch():
    try:
        return (
            subprocess_run(
                "git rev-parse --abbrev-ref HEAD", capture=True, print_fn=no_print_fn
            )
            .stdout.decode("utf-8")
            .rstrip("\n")
        )
    except Exception:
        return None


def get_git_hash(short=False) -> str:
    local_changes = (
        not subprocess_run("git status --porcelain", print_fn=no_print_fn)
        .stdout.decode("utf-8")
        .rstrip("\n")
        == ""
    )

    git_hash = (
        subprocess_run("git rev-parse --verify HEAD", print_fn=no_print_fn)
        .stdout.decode("utf-8")
        .rstrip("\n")
    )

    return (git_hash if not short else git_hash[:7]) + (
        "-SNAPSHOT" if local_changes else ""
    )


def get_ssm_vars(path: str, region: str):
    ssm_vars = get_ssm_parameters(path, region)
    return tuple(TerraformVariable.from_ssm_parameter(var) for var in ssm_vars)


def get_ssm_parameters(path, region):
    return run_aws_cli(
        f"aws ssm get-parameters-by-path --path {path} "
        f"--with-decryption --region {region}",
        print_fn=no_print_fn,
    )["Parameters"]


def get_ssm_parameter(name):
    return run_aws_cli(
        f"aws ssm get-parameter --name {name} --with-decryption",
        print_fn=no_print_fn,
    )["Parameter"]


@dataclass
class TerraformVariable:
    """Represents a Terraform variable, all variables are of type string"""

    name: str
    value: Any

    def to_tuple(self):
        return self.name, self.value

    @classmethod
    def from_command_line(cls, command_line):
        name, value = command_line
        return cls(name, value)

    @classmethod
    def from_ssm_parameter(cls, parameter):
        if parameter["Type"] in ("String", "SecureString"):
            value = parameter["Value"]
        elif parameter["Type"] == "StringList":
            values = (f'"{v}"' for v in parameter["Value"].split(","))
            value = f"[{','.join(values)}]"
        else:
            raise Exception(f"Unknown SSM parameter type {parameter['Type']}")

        return cls(parameter["Name"].split("/")[-1], value)


@dataclass
class ShellEnvironmentVariable:
    name: str
    value: Any

    @classmethod
    def from_ssm_parameter(cls, parameter):
        return cls(parameter["Name"].split("/")[-1], parameter["Value"])

    @staticmethod
    def ssm_parameters_to_shell_export_strings(parameters):
        return [
            ShellEnvironmentVariable.from_ssm_parameter(p).to_shell_export_string()
            for p in parameters
        ]

    def to_shell_export_string(self):
        return f"export {self.name}='{self.value}'"


@dataclass
class ApplyInfo:
    timestamp: datetime
    username: str
    git_commit_hash: str
    git_latest_tag: str

    @classmethod
    def current(cls):
        return cls(
            timestamp=datetime.utcnow(),
            username=os.environ["USER"],
            git_commit_hash=get_git_hash(short=True),
            git_latest_tag=get_git_latest_tag(),
        )

    def to_dict(self):
        return {
            "utc_at": get_formatted_utc_timestamp(),
            "username": self.username,
            "commit_hash": self.git_commit_hash,
            "latest_tag": self.git_latest_tag,
            "branch": get_git_branch(),
        }


def get_formatted_utc_timestamp():
    return datetime.utcnow().strftime("%Y-%m-%d %H:%M:%S")


SSO_PROFILE_NAME = "sso-profile"
SSO_START_URL = "https://phxlabs-insights.awsapps.com/start"
SSO_REGION = "us-east-1"
SSO_SQL_CLIENT_ROLE_NAME = "SQLClient"
SSO_ADMIN_ROLE_NAME = "AWSAdministratorAccess"

MASTER_ACCOUNT_NAME = "phxlabs"
OPS_ACCOUNT_NAME = "ops"
ANALYTICS_ACCOUNT_NAME = "analytics"


IGNORED_ACCOUNT_NAMES = (
    "Audit",
    "Log Archive",
    "dev-zephyr",  # deleted
    "prod-insights",  # deleted
    "lax-dev",  # deleted
    "oni-dev",  # deleted
)
# "ops",
# MASTER_ACCOUNT_NAME,


def get_sso_account_list(
    include_ops_account=False,
    include_master_account=False,
    include_analytics_account=False,
) -> Dict[str, str]:

    """
    List all accounts the current user has access to,
    and return a dict of account name to account id
    """

    access_token = get_sso_token()

    accounts = run_aws_cli(
        f"aws sso list-accounts --access-token {access_token} --region {SSO_REGION}",
        lambda r: r["accountList"],
        print_fn=no_print_fn,
    )

    ignored_account_names = (
        IGNORED_ACCOUNT_NAMES
        + ((OPS_ACCOUNT_NAME,) if not include_ops_account else ())
        + ((MASTER_ACCOUNT_NAME,) if not include_master_account else ())
        + ((ANALYTICS_ACCOUNT_NAME,) if not include_analytics_account else ())
    )

    return {
        account["accountName"]: account["accountId"]
        for account in accounts
        if account["accountName"] not in ignored_account_names
    }


def get_sso_token(print_fn=stderr_print):
    parser = ConfigParser(allow_no_value=True)
    parser.read(os.path.expanduser("~/.aws/config"))
    section = f"profile {SSO_PROFILE_NAME}"

    if section not in parser.sections():
        parser.add_section(section)

    parser.set(
        section,
        f"# this '{section}' section has been generated by AWS Easy Ingest sso.py script",
    )
    parser.set(section, "sso_start_url", SSO_START_URL)
    parser.set(section, "sso_region", SSO_REGION)
    with open(os.path.expanduser("~/.aws/config"), "w", encoding="utf-8") as f:
        parser.write(f)

    sso_credentials = _get_cached_sso_file_content(print_fn)

    utc_expires_at = datetime.strptime(
        sso_credentials["expiresAt"], "%Y-%m-%dT%H:%M:%SZ"
    )
    if utc_expires_at < datetime.utcnow():
        print_fn("SSO token has expired, refreshing...")
        _trigger_sso_login()
        sso_credentials = _get_cached_sso_file_content(print_fn)

    try:
        run_aws_cli(
            f"aws sso list-accounts --access-token {sso_credentials['accessToken']} --region {SSO_REGION}",
            print_fn=no_print_fn,
        )
    except Exception as e:
        print_fn("SSO token is invalid, refreshing...")
        _trigger_sso_login()
        sso_credentials = _get_cached_sso_file_content(print_fn)

    return sso_credentials["accessToken"]


def _get_cached_sso_file_content(print_fn):
    cached_sso_file_name = _get_cached_sso_file_name()
    if not cached_sso_file_name:
        print_fn("SSO token cannot be found, refreshing...")
        _trigger_sso_login()
        cached_sso_file_name = _get_cached_sso_file_name()

    with open(cached_sso_file_name, "r", encoding="utf-8") as f:
        return json.loads(f.read())


def _get_cached_sso_file_name():
    sso_path = Path("~/.aws/sso/cache").expanduser()
    files = [
        child
        for child in sso_path.iterdir()
        if re.search(r"[a-z0-9]{40}\.json$", str(child))
    ]

    if not files:
        return None
    return files[0]


def _trigger_sso_login():
    subprocess_run(
        "aws sso login --profile {}".format(SSO_PROFILE_NAME),
        capture=True,
        print_fn=no_print_fn,
    )


def terraform_init_command(bucket):
    return f"terraform init --reconfigure -backend-config=bucket={bucket}"


def get_account_type_and_product_name_from_aws_account_alias(alias):
    if match := re.search(
        r"phxlabs\-insights\-(?P<product>.+)\-(?P<account_type>.+)", alias
    ):
        return match.group("account_type"), match.group("product")
    else:
        raise Exception(f"Unknown AWS account alias pattern {alias}")


def get_var_option(
    ssm_path: str, terraform_backend_region: str, declared_vars: Set, vars: List[str]
) -> str:
    # read variables from SSM parameter store, command line and context, then re-inject them as terraform variables
    ssm_vars = dict(
        var.to_tuple()
        for var in get_ssm_vars(ssm_path, terraform_backend_region)
        if var.name in declared_vars
    )
    command_line_vars = dict(
        TerraformVariable.from_command_line(v).to_tuple() for v in vars
    )

    all_vars = ssm_vars | command_line_vars
    var_option = " ".join(
        f"--var '{var_name}={var_value}'" for var_name, var_value in all_vars.items()
    )
    return var_option, all_vars
