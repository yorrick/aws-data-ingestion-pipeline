resource "aws_vpc_endpoint" "vpc_kinesis_endpoint" {
  vpc_id            = aws_vpc.default.id
  service_name      = "com.amazonaws.${var.pipeline_region}.kinesis-streams"

  subnet_ids        = [
    # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
    # So we only associate private_without_internet_access_x network to endpoints
    # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
    aws_subnet.private_without_internet_access_a.id,
    aws_subnet.private_without_internet_access_b.id,
    aws_subnet.private_without_internet_access_d.id
  ]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Kinesis"
  }
}

resource "aws_vpc_endpoint" "vpc_firehose_endpoint" {
  vpc_id            = aws_vpc.default.id
  service_name      = "com.amazonaws.${var.pipeline_region}.kinesis-firehose"

  subnet_ids        = [
    # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
    # So we only associate private_without_internet_access_x network to endpoints
    # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
    aws_subnet.private_without_internet_access_a.id,
    aws_subnet.private_without_internet_access_b.id,
    aws_subnet.private_without_internet_access_d.id
  ]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Firehose"
  }
}

resource "aws_vpc_endpoint" "vpc_glue_endpoint" {
  vpc_id            = aws_vpc.default.id
  service_name      = "com.amazonaws.${var.pipeline_region}.glue"

  subnet_ids        = [
    # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
    # So we only associate private_without_internet_access_x network to endpoints
    # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
    aws_subnet.private_without_internet_access_a.id,
    aws_subnet.private_without_internet_access_b.id,
    aws_subnet.private_without_internet_access_d.id
  ]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Glue"
  }
}

resource "aws_vpc_endpoint" "vpc_s3_endpoint" {
  vpc_id            = aws_vpc.default.id
  service_name      = "com.amazonaws.${var.pipeline_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [
    aws_route_table.public_subnet.id,
    aws_route_table.private_with_internet_access_subnet.id,
    aws_route_table.private_without_internet_access_subnet.id
  ]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for S3"
  }
}

resource "aws_vpc_endpoint" "vpc_dynamodb_endpoint" {
  vpc_id            = aws_vpc.default.id
  service_name      = "com.amazonaws.${var.pipeline_region}.dynamodb"
  vpc_endpoint_type = "Gateway"

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for DynamoDB"
  }
}
