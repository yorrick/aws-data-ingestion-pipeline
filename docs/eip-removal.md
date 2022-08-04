## Elastic Network Interfaces (ENI)

Sometimes Terraform hangs when deleting an ENI, because the ENI is still in use, and Terraform doesn't know about it (see https://github.com/hashicorp/terraform-provider-aws/issues/10329)

Things to check:
 - Update VPC Endpoints to remove references to associated subnet (for DynamoDB and S3, reference is made through routes, for other services, reference is made through subnets)
 - Delete NAT gateways associated with subnet
 - Delete Lambda functions associated with subnet
