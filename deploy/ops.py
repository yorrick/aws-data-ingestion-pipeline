#!/usr/bin/env python3
import json
import re
import click
from utils import run_aws_cli, no_print_fn
from functools import partial

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


@click.group()
def tf():
    pass


@tf.command()
@click.argument("vpc-id")
@click.argument("zone")
def find_eni(vpc_id: str, zone: str):
    """
    ./deploy/ops.py find-eni $VPC_ID us-east-1b
    :param vpc_id:
    :param zone:
    :return:
    """
    subnets = run_aws_cli(
        f"aws ec2 describe-subnets "
        f"--filters '{_to_json_filter(vpc_id=vpc_id, availability_zone=zone)}' "
        f"--query 'Subnets[*].SubnetId'"
    )

    subnets_enis = run_aws_cli(
        f"aws ec2 describe-network-interfaces "
        f"--filters '{_to_json_filter(subnet_id=subnets)}'"
    )
    subnets_enis_ids = [
        eni["NetworkInterfaceId"] for eni in subnets_enis["NetworkInterfaces"]
    ]

    nat_gateway_enis = run_aws_cli(
        f"aws ec2 describe-nat-gateways --filter '{_to_json_filter(subnet_id=subnets)}' ",
        lambda r: dict(
            flatten(
                [
                    _extract_eni_info_for_nat_gateway(nat_gateway, subnets_enis_ids)
                    for nat_gateway in r["NatGateways"]
                ]
            )
        ),
    )
    # NAT Gateways are bound to a zone, so we don't need to filter by zone
    click.echo(
        f"Found ENIs for NAT Gateways: {json.dumps(nat_gateway_enis, indent=4)}, delete NAT Gateways so ENIs can be deleted"
    )

    vpc_endpoints_enis = run_aws_cli(
        f"aws ec2 describe-vpc-endpoints --filter '{_to_json_filter(vpc_id=vpc_id)}'",
        lambda r: dict(
            flatten(
                [
                    _extract_eni_info_for_vpc_endpoint(vpc_endpoint, subnets_enis_ids)
                    for vpc_endpoint in r["VpcEndpoints"]
                ]
            )
        ),
    )
    click.echo(
        f"Found ENIs for VPC Endpoints: {json.dumps(vpc_endpoints_enis, indent=4)}, update VPC Endpoints so ENIs can be deleted"
    )

    lambda_enis = {
        eni["NetworkInterfaceId"]: eni["Description"][len("AWS Lambda VPC ENI-") :]
        for eni in subnets_enis["NetworkInterfaces"]
        if eni["Description"].startswith("AWS Lambda VPC ENI-")
    }
    click.echo(
        f"Found ENIs for Lambdas: {json.dumps(lambda_enis, indent=4)}, delete Lambdas so ENIs can be deleted"
    )


def _extract_eni_info_for_nat_gateway(nat_gateway, subnets_enis):
    gateway_id = nat_gateway["NatGatewayId"]
    return [
        (address["NetworkInterfaceId"], gateway_id)
        for address in nat_gateway["NatGatewayAddresses"]
        if address["NetworkInterfaceId"] in subnets_enis
    ]


def _extract_eni_info_for_vpc_endpoint(vpc_endpoint, subnets_enis):
    endpoint_id = vpc_endpoint["VpcEndpointId"]
    return [
        (eni, endpoint_id)
        for eni in vpc_endpoint["NetworkInterfaceIds"]
        if eni in subnets_enis
    ]


def _to_json_filter(**kwargs):
    return json.dumps(
        [
            {"Name": k.replace("_", "-"), "Values": v if isinstance(v, list) else [v]}
            for k, v in kwargs.items()
        ],
        separators=(",", ":"),
    )


def flatten(list_of_list):
    return [item for sublist in list_of_list for item in sublist]


if __name__ == "__main__":
    tf()
