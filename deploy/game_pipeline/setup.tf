terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.21.0"
    }

    archive = {}

    null = {
      source = "hashicorp/null"
      version = "3.1.1"
    }

    databricks = {
      source = "databricks/databricks"
    }
  }

  backend "s3" {
    key = "pipeline"
    workspace_key_prefix = ""
  }

  required_version = "~> 1.1.7"
}

provider "aws" {
  region = var.pipeline_region
}

provider "aws" {
  region = var.terraform_backend_region
  alias = "terraform_backend_region"
}

provider "databricks" {
  alias    = "mws"
  host     = "https://accounts.cloud.databricks.com"
  username = var.databricks_account_username
  password = var.databricks_account_password
}

data "terraform_remote_state" "game_account" {
  backend = "s3"
  config = {
    bucket = var.game_account_remote_state_bucket
    key    = "account"
    region = var.terraform_backend_region
  }
}
