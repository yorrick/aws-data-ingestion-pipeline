terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.65.0"
    }
    archive = {}

    awscc = {
      source = "hashicorp/awscc"
      version = "0.72.1"
    }
  }

  backend "s3" {
    key = "account"
  }

  required_version = "~> 1.2.9"
}

module "lambda" {
  source  = "terraform-aws-modules/lambda/aws"
  version = "7.4.0"
}

provider "aws" {
  region = var.terraform_backend_region

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-operations"

#      managed_by = "hydra-telemetry-aws-ingest_terraform"
#      account_type = var.account_type
#      product_name = var.product_name
#      environment = var.environment_name
#      application = var.application_name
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
      application = "hydra-telemetry-aws-operations"
    }
  }
}

provider "aws" {
  region = var.backup_region
  alias = "backup"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      account_type = "prod"
      application = "hydra-telemetry-aws-operations"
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
      application = "hydra-telemetry-aws-operations"
    }
  }
}