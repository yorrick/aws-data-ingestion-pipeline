#!/usr/bin/env python3
import hashlib
import json
import os
import sys
import re
import time
import click
from click import ClickException


if __name__ == "__main__":
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)


from utils import (
    no_print_fn,
    current_aws_account,
    run_aws_cli,
)


@click.group()
def tf():
    pass


@tf.command()
@click.option("--schema_name", required=True)
@click.option("--glue_database_name", required=True)
@click.option("--role_name", required=True)
@click.option("--database_name", required=True)
@click.option("--workgroup_name", required=True)
def create_external_schema(
    schema_name, glue_database_name, role_name, database_name, workgroup_name
):
    create_schema_statement = f"""
        create external schema {schema_name} from data catalog
        database '{glue_database_name}'
        iam_role 'arn:aws:iam::{current_aws_account()}:role/{role_name}'
        create external database if not exists
    """
    _run_and_wait_for_redshift_statement(
        create_schema_statement, database_name, workgroup_name
    )

    for redshift_sso_user in _get_redshift_sso_users(database_name, workgroup_name):
        _run_and_wait_for_redshift_statement(
            f"""
                GRANT USAGE
                ON SCHEMA {schema_name}
                TO "{redshift_sso_user}"
            """,
            database_name,
            workgroup_name,
        )


@tf.command()
@click.option("--schema_name", required=True)
@click.option("--glue_database_name", required=True)
@click.option("--role_name", required=True)
@click.option("--database_name", required=True)
@click.option("--workgroup_name", required=True)
def destroy_external_schema(
    schema_name, glue_database_name, role_name, database_name, workgroup_name
):
    for redshift_sso_user in _get_redshift_sso_users(database_name, workgroup_name):
        _run_and_wait_for_redshift_statement(
            f"""
                REVOKE USAGE
                ON SCHEMA {schema_name}
                FROM "{redshift_sso_user}"
            """,
            database_name,
            workgroup_name,
            raise_on_error=False,
        )

    _run_and_wait_for_redshift_statement(
        f"drop schema {schema_name}",
        database_name,
        workgroup_name,
        raise_on_error=False,
    )


def _get_redshift_sso_users(database_name, workgroup_name):
    raw_sso_users = _run_and_wait_for_redshift_statement(
        f"""
            select usename from pg_user where usename like 'IAM:AWSReservedSSO_%' or usename like 'IAMR:AWSReservedSSO_%'
        """,
        database_name,
        workgroup_name,
    )["Records"]
    return sorted([row[0]["stringValue"] for row in raw_sso_users])


@tf.command()
@click.option("--user_name", required=True)
@click.option("--password", required=True)
@click.option("--database_name", required=True)
@click.option("--workgroup_name", required=True)
def create_user(user_name, password, database_name, workgroup_name):
    hashed_password = hashlib.md5(f"{password}{user_name}".encode("utf-8")).hexdigest()

    _run_and_wait_for_redshift_statement(
        f"""
        CREATE USER {user_name}
        PASSWORD 'md5{hashed_password}'
    """,
        database_name,
        workgroup_name,
    )

    schemas = _get_all_external_schemas(database_name, workgroup_name)

    _run_and_wait_for_redshift_statement(
        f"""
        GRANT USAGE
        ON SCHEMA {", ".join(schemas)}
        TO {user_name}
    """,
        database_name,
        workgroup_name,
    )

    _run_and_wait_for_redshift_statement(
        f"""
        grant select on all tables in schema public to {user_name}
    """,
        database_name,
        workgroup_name,
    )


@tf.command()
@click.option("--user_name", required=True)
@click.option("--password", required=True)
@click.option("--database_name", required=True)
@click.option("--workgroup_name", required=True)
def destroy_user(user_name, password, database_name, workgroup_name):
    # NOTE we could also fetch revoke DDL from v_generate_user_grant_revoke_ddl
    # We tried to create v_generate_user_grant_revoke_ddl using Redshift data API, but had strange errors with single quotes
    _run_and_wait_for_redshift_statement(
        f"""
        revoke select on all tables in schema public from {user_name}
    """,
        database_name,
        workgroup_name,
    )

    _run_and_wait_for_redshift_statement(
        f"""
        REVOKE ALL on schema public FROM {user_name}
    """,
        database_name,
        workgroup_name,
    )

    schemas = _get_all_external_schemas(database_name, workgroup_name)

    _run_and_wait_for_redshift_statement(
        f"""
        REVOKE USAGE
        ON SCHEMA {", ".join(schemas)}
        FROM {user_name}
    """,
        database_name,
        workgroup_name,
        raise_on_error=False,
    )

    _run_and_wait_for_redshift_statement(
        f"""DROP USER {user_name} """,
        database_name,
        workgroup_name,
        raise_on_error=False,
    )


def _get_all_external_schemas(database_name, workgroup_name):
    raw_external_schemas = _run_and_wait_for_redshift_statement(
        f"""
        SELECT schema_name
        FROM svv_all_schemas
        WHERE database_name = '{database_name}' AND schema_type = 'external'
    """,
        database_name,
        workgroup_name,
    )["Records"]

    return sorted([es[0]["stringValue"] for es in raw_external_schemas])


def _run_and_wait_for_redshift_statement(
    statement, database_name, workgroup_name, parameters={}, raise_on_error=True
):
    statement_id = _run_redshift_statement(
        statement, database_name, workgroup_name, parameters=parameters
    )
    return _wait_for_redshift_statement(statement_id, raise_on_error=raise_on_error)


def _run_redshift_statement(statement, database_name, workgroup_name, parameters):
    statement = re.sub("[ \n\t]+", " ", statement)
    parameters_values = json.dumps(
        [{"name": name, "value": value} for name, value in parameters.items()],
        separators=(",", ":"),
    )
    parameters = f"--parameters {json.dumps(parameters_values)}" if parameters else ""

    command = (
        f"""aws redshift-data execute-statement --database {database_name} """
        f"""--workgroup-name {workgroup_name} """
        f"""--sql {json.dumps(statement)} """
        f"""{parameters}"""
    )
    return run_aws_cli(command, lambda r: r["Id"], print_fn=no_print_fn)


def _wait_for_redshift_statement(statement_id, raise_on_error=True):
    while True:
        result = run_aws_cli(
            f"aws redshift-data describe-statement --id {statement_id}",
            print_fn=no_print_fn,
        )
        if result["Status"] in ("FINISHED", "FAILED", "ABORTED"):
            break
        time.sleep(1)

    if not result["Status"] == "FINISHED" and raise_on_error:
        raise ClickException(
            f"Statement {statement_id} failed:\n {json.dumps(result, indent=4)}"
        )

    if not result["HasResultSet"]:
        return None
    else:
        return run_aws_cli(
            f"aws redshift-data get-statement-result --id {statement_id}",
            print_fn=no_print_fn,
        )


if __name__ == "__main__":
    tf()
