terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.4.0"
    }
    archive = {}
    null = {
      source = "hashicorp/null"
      version = "3.1.1"
    }
  }

  backend "s3" {
    bucket = "phxlabs-test-ops"
    key = "default"
    workspace_key_prefix = "poc"
  }

  required_version = "~> 1.1.7"
}

provider "aws" {
  region = var.pipeline_region
}

provider "aws" {
  region = var.main_region
  alias = "main_region"
}

data "terraform_remote_state" "game-account" {
  backend = "s3"
  config = {
    bucket = "phxlabs-test-ops"
    key    = "poc/account"
    region = var.main_region
  }
}
