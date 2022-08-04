resource "aws_vpc_endpoint" "vpc_kinesis_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.pipeline_region}.kinesis-streams"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Kinesis"
  }
}

resource "aws_vpc_endpoint" "vpc_firehose_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.pipeline_region}.kinesis-firehose"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Firehose"
  }
}

resource "aws_vpc_endpoint" "vpc_glue_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.pipeline_region}.glue"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Glue"
  }
}

resource "aws_vpc_endpoint" "vpc_s3_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.pipeline_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(
    [for route_table in aws_route_table.airflow_public_subnet: route_table.id],
    [for route_table in aws_route_table.airflow_private_with_internet_access_subnet: route_table.id],
    [for route_table in aws_route_table.private_without_internet_access_subnet: route_table.id]
  )

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for S3"
  }
}

resource "aws_vpc_endpoint" "vpc_dynamodb_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.pipeline_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(
    [for route_table in aws_route_table.airflow_public_subnet: route_table.id],
    [for route_table in aws_route_table.airflow_private_with_internet_access_subnet: route_table.id],
    [for route_table in aws_route_table.private_without_internet_access_subnet: route_table.id]
  )

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for DynamoDB"
  }
}
