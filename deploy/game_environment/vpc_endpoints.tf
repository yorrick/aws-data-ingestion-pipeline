# TODO add policies to all endpoints?

locals {
  subnet_ids = [for subnet in aws_subnet.private_without_internet_access: subnet.id]
}

resource "aws_vpc_endpoint" "vpc_kinesis_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.kinesis-streams"
  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Kinesis"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_kinesis_endpoint" {
  count = length(local.subnet_ids)
  vpc_endpoint_id = aws_vpc_endpoint.vpc_kinesis_endpoint.id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_sqs_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.sqs"
  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for SQS"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_sqs_endpoint" {
  count = length(local.subnet_ids)
  vpc_endpoint_id = aws_vpc_endpoint.vpc_sqs_endpoint.id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_athena_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.athena"
  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Athena"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_athena_endpoint" {
  count = length(local.subnet_ids)
  vpc_endpoint_id = aws_vpc_endpoint.vpc_athena_endpoint.id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_cloudwatch_endpoint" {
  # this is needed for Lambda Insights only, because Lambda Insight extension makes calls to CW API through the network
  # (which is not the way logs are collected for regular logs that go through AWS internal data pane)
  count             = var.enable_lambda_insights ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.logs"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Cloudwatch"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_cloudwatch_endpoint" {
  count             = var.enable_lambda_insights ? length(local.subnet_ids) : 0
  vpc_endpoint_id = aws_vpc_endpoint.vpc_cloudwatch_endpoint[0].id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_glue_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.glue"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Glue"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_glue_endpoint" {
  count = length(local.subnet_ids)
  vpc_endpoint_id = aws_vpc_endpoint.vpc_glue_endpoint.id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_s3_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.s3"
  # for S3 we can use gateway endpoints that are free of charge
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(
    [for route_table in aws_route_table.public_subnet: route_table.id],
    [for route_table in aws_route_table.private_with_internet_access_subnet: route_table.id],
    [for route_table in aws_route_table.private_without_internet_access_subnet: route_table.id]
  )

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for S3"
  }
}

resource "aws_vpc_endpoint" "vpc_dynamodb_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.dynamodb"
  # for DynamoDB we can use gateway endpoints that are free of charge
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(
    [for route_table in aws_route_table.public_subnet: route_table.id],
    [for route_table in aws_route_table.private_with_internet_access_subnet: route_table.id],
    [for route_table in aws_route_table.private_without_internet_access_subnet: route_table.id]
  )

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for DynamoDB"
  }
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_ssm_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ssm"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for SSM"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_ssm_endpoint" {
  count = var.create_ssm_ressources_for_private_subnets_without_internet_access ? length(local.subnet_ids) : 0
  vpc_endpoint_id = aws_vpc_endpoint.vpc_ssm_endpoint[0].id
  subnet_id       = local.subnet_ids[count.index]
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_session_manager_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ssmmessages"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Session Manager"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_session_manager_endpoint" {
  count = var.create_ssm_ressources_for_private_subnets_without_internet_access ? length(local.subnet_ids) : 0
  vpc_endpoint_id = aws_vpc_endpoint.vpc_session_manager_endpoint[0].id
  subnet_id       = local.subnet_ids[count.index]
}

# this is used so we can access EC2 instances that sit in private subnets without internet access, directly from
# SSM Session Manager. See https://aws.amazon.com/premiumsupport/knowledge-center/ec2-systems-manager-vpc-endpoints/
resource "aws_vpc_endpoint" "vpc_ec2messages_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.ec2messages"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for EC2 Messages"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_ec2messages_endpoint" {
  count = var.create_ssm_ressources_for_private_subnets_without_internet_access ? length(local.subnet_ids) : 0
  vpc_endpoint_id = aws_vpc_endpoint.vpc_ec2messages_endpoint[0].id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_kms_endpoint" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.kms"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for KMS"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_kms_endpoint" {
  count = length(local.subnet_ids)
  vpc_endpoint_id = aws_vpc_endpoint.vpc_kms_endpoint.id
  subnet_id       = local.subnet_ids[count.index]
}

resource "aws_vpc_endpoint" "vpc_cloudwatch_logs_endpoint" {
  count             = var.create_ssm_ressources_for_private_subnets_without_internet_access ? 1 : 0
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.environment_region}.logs"

  private_dns_enabled = true
  vpc_endpoint_type = "Interface"

  security_group_ids = [aws_security_group.allow_all.id]

  tags = {
    application = "hydra-telemetry-aws-global"
    Name = "${terraform.workspace} endpoint for Cloudwatch logs"
  }
}

# VPC endpoint subnets should be in different availability zones supported by the VPC endpoint service.
# So we only associate private_without_internet_access_x network to endpoints
# For other subnets, traffic will go through private_without_internet_access_x networks to reach endpoint
# Using aws_vpc_endpoint_subnet_association instead of subnet_ids in aws_vpc_endpoint makes TF cleanup resources in correct order during destroy
resource "aws_vpc_endpoint_subnet_association" "vpc_cloudwatch_logs_endpoint" {
  count = var.create_ssm_ressources_for_private_subnets_without_internet_access ? length(local.subnet_ids) : 0
  vpc_endpoint_id = aws_vpc_endpoint.vpc_cloudwatch_logs_endpoint[0].id
  subnet_id       = local.subnet_ids[count.index]
}
