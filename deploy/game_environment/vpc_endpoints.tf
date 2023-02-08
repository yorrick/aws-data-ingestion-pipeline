# TODO add security group to Interface type endpoints
# TODO add policies to all endpoints?

resource "aws_vpc_endpoint" "vpc_kinesis_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.kinesis-streams"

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

resource "aws_vpc_endpoint" "vpc_cloudwatch_endpoint" {
  # this is needed for Lambda Insights only, because Lambda Insight extension makes calls to CW API through the network
  # (which is not the way logs are collected for regular logs that go through AWS internal data pane)
  count             = var.enable_lambda_insights ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.logs"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Cloudwatch"
  }
}

resource "aws_vpc_endpoint" "vpc_glue_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.glue"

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
  service_name      = "com.amazonaws.${var.environment_region}.s3"
  # for S3 we can use gateway endpoints that are free of charge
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
  service_name      = "com.amazonaws.${var.environment_region}.dynamodb"
  # for DynamoDB we can use gateway endpoints that are free of charge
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

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_ssm_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ssm"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for SSM"
  }
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_session_manager_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ssmmessages"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Session Manager"
  }
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_ec2messages_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ec2messages"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for EC2 Messages"
  }
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_kms_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.kms"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for KMS"
  }
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_cloudwatch_logs_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.logs"

  # VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
  # So we only associate private_without_internet_access_x network to endpoints
  # For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
  subnet_ids        = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} endpoint for Cloudwatch logs"
  }
}
