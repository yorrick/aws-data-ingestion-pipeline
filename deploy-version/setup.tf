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
    workspace_key_prefix = "poc"
    region = "ca-central-1"
  }

#  backend "local" {
#    path = ".state/telemetry-poc.tf"
#  }

  required_version = ">=1.1.7"
}

provider "aws" {
  region = "ca-central-1"
}

data "terraform_remote_state" "deploy-account" {
  backend = "s3"
  config = {
    bucket = "phxlabs-test-ops"
    key    = "poc/account"
    region = var.region
  }
}
