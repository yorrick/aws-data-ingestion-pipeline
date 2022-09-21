# WARNING there should not be any non standard imports in this file since it's used by the CI/CD scripts
import json
from dataclasses import dataclass
from datetime import datetime
from json import JSONDecodeError
import subprocess
from typing import Callable, Any, Dict
import os
import inspect


no_print_fn = lambda _: _


def run_aws_cli(
    command: str,
    json_extract_fn: Callable[[Dict], Any] = lambda r: r,
    parse_output=True,
    print_fn: Callable = print,
) -> Any:
    stdout = subprocess_run(command, capture=True, print_fn=print_fn).stdout.decode(
        "utf-8"
    )

    if not parse_output:
        return stdout

    try:
        response_dict = json.loads(stdout) if stdout else {}
    except JSONDecodeError as e:
        print_fn(f'Could not parse "{stdout}" as json')
        raise e

    try:
        return json_extract_fn(response_dict)
    except KeyError as e:
        print_fn(
            f'Could not extract "{inspect.getsource(json_extract_fn)}" from "{stdout}"'
        )
        raise e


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


def get_git_hash() -> str:
    local_changes = not subprocess_run("git status --porcelain").stdout.decode("utf-8").rstrip("\n") == ""
    return (
        subprocess_run("git rev-parse --verify HEAD").stdout.decode("utf-8").rstrip("\n") + (
            "-SNAPSHOT" if local_changes else ""
        )
    )


def get_environment_ssm_vars(environment_name, environment_region):
    ssm_vars = get_ssm_parameters(f"/environment/{environment_name}/terraform_variables", environment_region)
    return tuple(TerraformVariable.from_ssm_parameter(var) for var in ssm_vars)


def get_ssm_parameters(path, region):
    ssm_vars = subprocess_run(
        f"aws ssm get-parameters-by-path --path {path} "
        f"--with-decryption --region {region}", capture=True, print_fn=no_print_fn)
    return json.loads(ssm_vars.stdout.decode("utf-8"))["Parameters"]


@dataclass
class TerraformVariable:
    """Represents a Terraform variable, all variables are of type string"""
    name: str
    value: Any

    def to_tuple(self):
        return self.name, self.value

    @classmethod
    def from_command_line(cls, command_line):
        name, value = command_line.split("=")
        return cls(name, value)

    @classmethod
    def from_ssm_parameter(cls, parameter):
        if parameter["Type"] in ("String", "SecureString"):
            value = parameter["Value"]
        elif parameter["Type"] == "StringList":
            values = (f'"{v}"' for v in parameter['Value'].split(","))
            value = f"[{','.join(values)}]"
        else:
            raise Exception(f"Unknown SSM parameter type {parameter['Type']}")

        return cls(parameter["Name"].split("/")[-1], value)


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
        return [
            TerraformVariable("apply_utc_timestamp", self.timestamp.isoformat()),
            TerraformVariable("apply_username", self.username),
            TerraformVariable("apply_git_commit_hash", self.git_commit_hash),
        ]
