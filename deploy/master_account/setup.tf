terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.29.0"
    }
    archive = {}
  }

  backend "s3" {
    key = "account"
  }

  required_version = "~> 1.2.9"
}

provider "aws" {
  region = var.terraform_backend_region

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-master"
    }
  }
}

provider "aws" {
  region = "us-east-1"
  alias = "main"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-master"
    }
  }
}

provider "aws" {
  region = "us-west-2"
  alias = "us-west-2"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-master"
    }
  }
}

provider "aws" {
  region = "ca-central-1"
  alias = "ca-central-1"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-master"
    }
  }
}
