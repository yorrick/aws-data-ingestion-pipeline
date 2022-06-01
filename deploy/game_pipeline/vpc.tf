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

resource "aws_subnet" "private_with_internet_access" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.pipeline_region}${each.value}"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = cidrsubnet(aws_vpc.main.cidr_block, 4, index(var.availability_zones, each.value))
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet with internet access zone ${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_without_internet_access" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.pipeline_region}${each.value}"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = cidrsubnet(aws_vpc.main.cidr_block, 4,
    length(aws_subnet.private_with_internet_access) + index(var.availability_zones, each.value))
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet without internet access zone ${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "public" {
  for_each = toset(var.availability_zones)
  vpc_id                  = aws_vpc.main.id
  availability_zone       = "${var.pipeline_region}${each.value}"
  # for public subnets, blocks start at "10.0.192.0/24", so we have roomm to make private blocks bigger
  # public blocks have only 2^8 = 256 addresses
  cidr_block              = cidrsubnet("10.0.128.0/16", 8, 192 + index(var.availability_zones, each.value))
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace} public subnet zone ${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_nat_gateway" "nat_gateway" {
  for_each = toset(var.availability_zones)
  subnet_id     = aws_subnet.public[each.value].id
  allocation_id = aws_eip.nat_gateway_eip[each.value].id

  tags = {
    tf_workspace = terraform.workspace
    Name = "${terraform.workspace} zone ${each.value}"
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

resource "aws_route_table" "private_with_internet_access_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_gateway[each.value].id
  }

  tags = {
    Name = "${terraform.workspace} route table for private subnets with internet access zone ${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "private_without_internet_access_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${terraform.workspace} route table for private subnets without internet access zone ${each.value}"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "public_subnet" {
  for_each = toset(var.availability_zones)
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${terraform.workspace} route table for public subnets"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table_association" "private_with_internet_access" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.private_with_internet_access[each.value].id
  route_table_id = aws_route_table.private_with_internet_access_subnet[each.value].id
}

resource "aws_route_table_association" "private_without_internet_access" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.private_without_internet_access[each.value].id
  route_table_id = aws_route_table.private_without_internet_access_subnet[each.value].id
}

resource "aws_route_table_association" "public" {
  for_each = toset(var.availability_zones)
  subnet_id      = aws_subnet.public[each.value].id
  route_table_id = aws_route_table.public_subnet[each.value].id
}

resource "aws_network_acl" "private_with_internet_access_subnet_acls" {
  vpc_id     = aws_vpc.main.id

  subnet_ids = [for subnet in aws_subnet.private_with_internet_access: subnet.id]

  # Ephemeral ports
  ingress {
    rule_no    = 2
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  dynamic "ingress" {
    for_each = toset(var.availability_zones)
    content {
      rule_no    = 10 + index(var.availability_zones, ingress.value)
      protocol   = "tcp"
      action     = "allow"
      cidr_block = aws_subnet.public[ingress.value].cidr_block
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
    Name = "${terraform.workspace} for private subnets with internet access"
    tf_workspace = terraform.workspace
  }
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
      cidr_block = aws_subnet.public[ingress.value].cidr_block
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
    Name = "${terraform.workspace} for private subnets without internet access"
    tf_workspace = terraform.workspace
  }
}

resource "aws_network_acl" "public_subnet_acls" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = [for subnet in aws_subnet.public: subnet.id]

  # Ephemeral ports
  ingress {
    rule_no    = 2
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  ingress {
    rule_no    = 10
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 22
    to_port    = 22
  }

  dynamic "ingress" {
    for_each = toset(var.availability_zones)
    content {
      rule_no    = 100 + index(var.availability_zones, ingress.value)
      protocol   = "tcp"
      action     = "allow"
      cidr_block = aws_subnet.private_with_internet_access[ingress.value].cidr_block
      from_port  = 0
      to_port    = 65535
    }
  }

  dynamic "ingress" {
    for_each = toset(var.availability_zones)
    content {
      rule_no    = 110 + index(var.availability_zones, ingress.value)
      protocol   = "tcp"
      action     = "allow"
      cidr_block = aws_subnet.private_without_internet_access[ingress.value].cidr_block
      from_port  = 0
      to_port    = 65535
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
    Name = "${terraform.workspace} for public"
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

resource "aws_security_group" "dax_sg" {
  name        = "${terraform.workspace}-dax_sg"
  vpc_id      = aws_vpc.main.id

  ingress {
    # DAX port
    from_port   = 8111
    to_port     = 8111
    protocol    = "TCP"
    security_groups = [aws_security_group.lambda_sg.id]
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
