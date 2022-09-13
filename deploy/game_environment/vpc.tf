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
locals {
  # for each zone: airflow_private_with_internet_access, private_without_internet_access, airflow_public
  subnet_sizes = [4, 4, 8]
  subnet_number_per_zone = length(local.subnet_sizes)
  subnet_cidr_blocks = cidrsubnets(
    aws_vpc.main.cidr_block,
    # 4, 4, 8 for zone 1; 4, 4, 8 for zone 2; 4, 4, 8 for zone 3
    flatten([for i in range(0, length(var.availability_zones)): local.subnet_sizes])...
  )
}

resource "aws_subnet" "airflow_private_with_internet_access" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.environment_region}${each.value}"
  cidr_block              = local.subnet_cidr_blocks[0 + (local.subnet_number_per_zone * index(var.availability_zones, each.value))]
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
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = local.subnet_cidr_blocks[1 + (local.subnet_number_per_zone * index(var.availability_zones, each.value))]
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
  # public blocks have only 2^8 = 256 addresses
  cidr_block              = local.subnet_cidr_blocks[2 + (local.subnet_number_per_zone * index(var.availability_zones, each.value))]
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace}-airflow_public-${each.value}"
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
  vpc = true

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
    Name = "${terraform.workspace}-airflow_private_with_internet_access_subnet-${each.value}"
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
    Name = "${terraform.workspace}-airflow_public_subnet-${each.value}"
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
    Name = "${terraform.workspace}-airflow_subnet_acls"
    tf_workspace = terraform.workspace
  }
}

resource "aws_security_group" "allow_all" {
  name        = "${terraform.workspace}-allow_all"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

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
