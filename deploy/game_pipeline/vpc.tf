resource "aws_vpc" "default" {
  cidr_block = "10.0.0.0/16"

  enable_dns_hostnames = true
  enable_dns_support = true

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_with_internet_access_a" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}a"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.0.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet with internet access zone a"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_with_internet_access_b" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}b"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.16.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet with internet access zone b"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_with_internet_access_d" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}d"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.32.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet with internet access zone d"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_without_internet_access_a" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}a"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.48.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet without internet access zone a"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_without_internet_access_b" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}b"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.64.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet without internet access zone b"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "private_without_internet_access_d" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}d"
  # Since lambda uses a lot of addresses, we allow for 2^12 (4096) addresses in each subnet
  cidr_block              = "10.0.80.0/20"
  map_public_ip_on_launch = false

  tags = {
    Name = "${terraform.workspace} private subnet without internet access zone d"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}a"
  cidr_block              = "10.0.127.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace} public subnet zone a"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "public_b" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}b"
  cidr_block              = "10.0.128.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace} public subnet zone b"
    tf_workspace = terraform.workspace
  }
}

resource "aws_subnet" "public_d" {
  vpc_id                  = aws_vpc.default.id
  availability_zone       = "${var.pipeline_region}d"
  cidr_block              = "10.0.129.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "${terraform.workspace} public subnet zone d"
    tf_workspace = terraform.workspace
  }
}

resource "aws_nat_gateway" "nat_gateway_a" {
  subnet_id     = aws_subnet.public_a.id
  allocation_id = aws_eip.eip_a.id

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [aws_internet_gateway.default]
}

resource "aws_nat_gateway" "nat_gateway_b" {
  subnet_id     = aws_subnet.public_b.id
  allocation_id = aws_eip.eip_b.id

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [aws_internet_gateway.default]
}

resource "aws_nat_gateway" "nat_gateway_d" {
  subnet_id     = aws_subnet.public_d.id
  allocation_id = aws_eip.eip_d.id

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [aws_internet_gateway.default]
}

resource "aws_eip" "eip_a" {
  vpc = true

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_eip" "eip_b" {
  vpc = true

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_eip" "eip_d" {
  vpc = true

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }
}

resource "aws_internet_gateway" "default" {
  vpc_id = aws_vpc.default.id

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "private_with_internet_access_subnet" {
  vpc_id = aws_vpc.default.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_gateway_a.id
  }

  tags = {
    Name = "${terraform.workspace} route table for private subnets with internet access"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table" "private_without_internet_access_subnet" {
  vpc_id = aws_vpc.default.id

  tags = {
    Name = "${terraform.workspace} route table for private subnets without internet access"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table_association" "private_with_internet_access_a" {
  subnet_id      = aws_subnet.private_with_internet_access_a.id
  route_table_id = aws_route_table.private_with_internet_access_subnet.id
}

resource "aws_route_table_association" "private_with_internet_access_b" {
  subnet_id      = aws_subnet.private_with_internet_access_b.id
  route_table_id = aws_route_table.private_with_internet_access_subnet.id
}

resource "aws_route_table_association" "private_with_internet_access_d" {
  subnet_id      = aws_subnet.private_with_internet_access_d.id
  route_table_id = aws_route_table.private_with_internet_access_subnet.id
}

resource "aws_route_table_association" "private_without_internet_access_a" {
  subnet_id      = aws_subnet.private_without_internet_access_a.id
  route_table_id = aws_route_table.private_without_internet_access_subnet.id
}

resource "aws_route_table_association" "private_without_internet_access_b" {
  subnet_id      = aws_subnet.private_without_internet_access_b.id
  route_table_id = aws_route_table.private_without_internet_access_subnet.id
}

resource "aws_route_table_association" "private_without_internet_access_d" {
  subnet_id      = aws_subnet.private_without_internet_access_d.id
  route_table_id = aws_route_table.private_without_internet_access_subnet.id
}

resource "aws_route_table" "public_subnet" {
  vpc_id = aws_vpc.default.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.default.id
  }

  tags = {
    Name = "${terraform.workspace} route table for public subnets"
    tf_workspace = terraform.workspace
  }
}

resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public_subnet.id
}

resource "aws_route_table_association" "public_b" {
  subnet_id      = aws_subnet.public_b.id
  route_table_id = aws_route_table.public_subnet.id
}

resource "aws_route_table_association" "public_d" {
  subnet_id      = aws_subnet.public_d.id
  route_table_id = aws_route_table.public_subnet.id
}


resource "aws_network_acl" "private_with_internet_access_subnet_acls" {
  vpc_id     = aws_vpc.default.id
  subnet_ids = [
    aws_subnet.private_with_internet_access_a.id,
    aws_subnet.private_with_internet_access_b.id,
    aws_subnet.private_with_internet_access_d.id
  ]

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
    cidr_block = aws_subnet.public_a.cidr_block
    from_port  = 22
    to_port    = 22
  }

  ingress {
    rule_no    = 11
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.public_b.cidr_block
    from_port  = 22
    to_port    = 22
  }

  ingress {
    rule_no    = 12
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.public_d.cidr_block
    from_port  = 22
    to_port    = 22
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
  vpc_id     = aws_vpc.default.id
  subnet_ids = [
    aws_subnet.private_without_internet_access_a.id,
    aws_subnet.private_without_internet_access_b.id,
    aws_subnet.private_without_internet_access_d.id
  ]

  # All TCP, necessary for lambda comunication
  ingress {
    rule_no    = 2
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 10
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.public_a.cidr_block
    from_port  = 22
    to_port    = 22
  }

  ingress {
    rule_no    = 11
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.public_b.cidr_block
    from_port  = 22
    to_port    = 22
  }

  ingress {
    rule_no    = 12
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.public_d.cidr_block
    from_port  = 22
    to_port    = 22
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
  vpc_id     = aws_vpc.default.id
  subnet_ids = [
    aws_subnet.public_a.id,
    aws_subnet.public_b.id,
    aws_subnet.public_d.id
  ]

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

  ingress {
    rule_no    = 100
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_with_internet_access_a.cidr_block
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 101
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_with_internet_access_b.cidr_block
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 102
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_with_internet_access_d.cidr_block
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 110
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_without_internet_access_a.cidr_block
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 111
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_without_internet_access_b.cidr_block
    from_port  = 0
    to_port    = 65535
  }

  ingress {
    rule_no    = 112
    protocol   = "tcp"
    action     = "allow"
    cidr_block = aws_subnet.private_without_internet_access_d.cidr_block
    from_port  = 0
    to_port    = 65535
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
  vpc_id      = aws_vpc.default.id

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
  vpc_id      = aws_vpc.default.id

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
