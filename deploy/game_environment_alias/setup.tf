terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.31.0"
    }
    archive = {}
    null = {
      source = "hashicorp/null"
      version = "3.3.0"
    }
  }

  backend "s3" {
    key = "environment_alias"
    workspace_key_prefix = ""
  }

  required_version = "~> 1.2.9"
}

provider "aws" {
  region = var.environment_alias_region

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
      application = "hydra-telemetry-aws-ingest"
      account_type = var.account_type
      environment = var.environment_name
      product_name = var.product_name
    }
  }
}

provider "aws" {
  region = var.terraform_backend_region
  alias = "terraform_backend_region"

  default_tags {
    tags = {
      managed_by = "hydra-telemetry-aws-ingest_terraform"
    }
  }
}

# We can directly fetch outputs from account TF state since permissions are handled at account level (if you have access to an environment, you have access to the account)
data "terraform_remote_state" "game_account" {
  backend = "s3"
  config = {
    bucket = var.game_account_remote_state_bucket
    key    = "account"
    region = var.terraform_backend_region
  }
}

# We can directly fetch outputs from account TF state since permissions are handled at account level (if you have access to an environment, you have access to the account)
data "terraform_remote_state" "game_environment" {
  backend = "s3"
  config = {
    bucket = var.game_account_remote_state_bucket
    key    = "${var.environment_name}/environment"
    region = var.terraform_backend_region
  }
}
