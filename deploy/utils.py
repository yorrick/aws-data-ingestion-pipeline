import json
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
