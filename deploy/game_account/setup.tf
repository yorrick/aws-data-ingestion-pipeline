terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.29.0"
    }
    archive = {}
    external = {}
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
      product_name = var.product_name
      account_type = var.account_type
      application = "hydra-telemetry-aws-global"
    }
  }
}

provider "aws" {
  region = var.backup_region
  alias = "backup"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      product_name = var.product_name
      account_type = var.account_type
      application = "hydra-telemetry-aws-global"
    }
  }
}

provider "aws" {
  region = "us-east-1"
  alias = "main"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      product_name = var.product_name
      account_type = var.account_type
      application = "hydra-telemetry-aws-global"
    }
  }
}
