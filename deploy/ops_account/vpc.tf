resource "aws_default_vpc" "default" {
  tags = {
    Name = "Default VPC"
  }
}

resource "aws_security_group" "allow_outbound" {
  name        = "allow_all_outbound"
  vpc_id      = aws_default_vpc.default.id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    environment = terraform.workspace
  }
}

module "vpc_flow_log" {
  source = "../modules/vpc-flow-log"

  vpc_id = var.default_vpc_id
  resource_prefix = terraform.workspace

  tags = {}
}
