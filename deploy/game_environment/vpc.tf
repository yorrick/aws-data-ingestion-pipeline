resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  enable_dns_hostnames = true
  enable_dns_support = true

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    tf_workspace = terraform.workspace
  }
}

# pre allocating blocks of IP addresses allows to avoid re-creating all resources when we add subnets
variable "per_az_subnet_sizes" {
  default = [
    {"name": "private_with_internet_access", "new_bits": 4},  # 2^(32 - 16 - 4) = 2^12 = 4096 addresses, used by Lambda. Lambda does NOT use a lot of addresses anymore (see https://aws.amazon.com/blogs/compute/announcing-improved-vpc-networking-for-aws-lambda-functions/) so this network is too big for its current purpose
    {"name": "private_without_internet_access", "new_bits": 4},  # 2^(32 - 16 - 4) = 2^12 = 4096 addresses
    {"name": "public", "new_bits": 8},  # 2^(32 - 16 - 8) = 2^8 = 256 addresses
  ]
}

locals {
  per_az_networks = flatten([for az in var.availability_zones: [
    for subnet_info in var.per_az_subnet_sizes: {
      "name": subnet_info["name"] == null ? null : "${subnet_info["name"]}-${az}",
      "new_bits": subnet_info["new_bits"],
    }
  ]])
}

# https://registry.terraform.io/modules/hashicorp/subnets/cidr/latest
module "telemetry_api_subnet_cidr_blocks" {
  source = "hashicorp/subnets/cidr"

  base_cidr_block = aws_vpc.main.cidr_block
  networks = concat(
    local.per_az_networks,
    # new networks would be added here
    # refer to the module documentation to split networks or keep some space reserved etc...
  )
}


output "vpc_main_cidr_block" {
  value = aws_vpc.main.cidr_block
}

resource "aws_subnet" "airflow_private_with_internet_access" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.environment_region}${each.value}"
  cidr_block              = module.telemetry_api_subnet_cidr_blocks.network_cidr_blocks["private_with_internet_access-${each.value}"]
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace}-airflow_private_with_internet_access-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_without_internet_access" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.environment_region}${each.value}"
  cidr_block              = module.telemetry_api_subnet_cidr_blocks.network_cidr_blocks["private_without_internet_access-${each.value}"]
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace}-private_without_internet_access-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "airflow_public" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.environment_region}${each.value}"
  cidr_block              = module.telemetry_api_subnet_cidr_blocks.network_cidr_blocks["public-${each.value}"]
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace}-public-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_nat_gateway" "nat_gateway" {
  for_each = toset(var.availability_zones)
  subnet_id     = aws_subnet.airflow_public[each.value].id
  allocation_id = aws_eip.nat_gateway_eip[each.value].id

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace}-${each.value}"
  }

  depends_on = [aws_internet_gateway.main]
}

resource "aws_eip" "nat_gateway_eip" {
  for_each = toset(var.availability_zones)
  domain = "vpc"

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "airflow_private_with_internet_access_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_gateway[each.value].id
  }

  tags = {
    Name = "${terraform.workspace}-private_with_internet_access_subnet-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "private_without_internet_access_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${terraform.workspace}-private_without_internet_access_subnet-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "airflow_public_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${terraform.workspace}-public_subnet-${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table_association" "airflow_private_with_internet_access" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.airflow_private_with_internet_access[each.value].id
  route_table_id = aws_route_table.airflow_private_with_internet_access_subnet[each.value].id
}

resource "aws_route_table_association" "private_without_internet_access" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.private_without_internet_access[each.value].id
  route_table_id = aws_route_table.private_without_internet_access_subnet[each.value].id
}

resource "aws_route_table_association" "airflow_public" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.airflow_public[each.value].id
  route_table_id = aws_route_table.airflow_public_subnet[each.value].id
}

resource "aws_network_acl" "private_without_internet_access_subnet_acls" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = [for subnet in aws_subnet.private_without_internet_access: subnet.id]

  # All TCP, necessary for lambda communication
  ingress {
    rule_no    = 2
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 65535
  }

  dynamic "ingress" {
    for_each = toset(var.availability_zones)
    content {
      rule_no    = 10 + index(var.availability_zones, ingress.value)
      protocol   = "tcp"
      action     = "allow"
      cidr_block = aws_subnet.airflow_public[ingress.value].cidr_block
      from_port  = 22
      to_port    = 22
    }
  }

  egress {
    rule_no    = 1
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 65535
  }

  tags = {
    Name = "${terraform.workspace}-private_without_internet_access_subnet_acls"
    tf_workspace = terraform.workspace
  }
}

resource "aws_network_acl" "airflow_subnet_acls" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = concat(
    [for subnet in aws_subnet.airflow_public: subnet.id],
    [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id],
  )

  ingress {
    rule_no    = 100
    protocol   = "tcp"
    action     = "deny"
    cidr_block = "0.0.0.0/0"
    from_port  = 22
    to_port    = 22
  }

  ingress {
    rule_no    = 10000
    protocol   = "-1"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  egress {
    rule_no    = 1
    protocol   = "-1"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  tags = {
    Name = "${terraform.workspace}-subnet_acls"
    tf_workspace = terraform.workspace
  }
}

resource "aws_security_group" "allow_all" {
  name        = "${terraform.workspace}-allow_all"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_security_group" "lambda_sg" {
  name        = "${terraform.workspace}-lambda_sg"
  vpc_id      = aws_vpc.main.id

  # inbound rules are not useful for lambda SGs
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_security_group" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  name        = "${terraform.workspace}-telemetry_airflow"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow all HTTPS traffic on port 5432 for the Amazon Aurora PostgreSQL metadata database (owned by Amazon MWAA)"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    self        = true
  }

  ingress {
    description = "Allow all TCP traffic on port 443 for the Apache Airflow Web server"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    self        = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace}-telemetry_airflow"
  }
}


resource "aws_flow_log" "main" {
  iam_role_arn    = aws_iam_role.main_log_flow.arn
  log_destination = aws_cloudwatch_log_group.main_log_flow.arn
  traffic_type    = "REJECT"
  vpc_id          = aws_vpc.main.id
}

resource "aws_cloudwatch_log_group" "main_log_flow" {
  name = "/vpc/${terraform.workspace}_log_flow"
  retention_in_days = 30
}

data "aws_iam_policy_document" "main_log_flow_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "main_log_flow" {
  name               = "${terraform.workspace}_log_flow"
  assume_role_policy = data.aws_iam_policy_document.main_log_flow_assume_role.json
}

data "aws_iam_policy_document" "main_log_flow" {
  statement {
    effect = "Allow"

    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams",
    ]

    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "main_log_flow" {
  name   = "${terraform.workspace}_log_flow"
  role   = aws_iam_role.main_log_flow.id
  policy = data.aws_iam_policy_document.main_log_flow.json
}
