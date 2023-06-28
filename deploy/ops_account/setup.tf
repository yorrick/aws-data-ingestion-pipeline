terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.65.0"
    }
    archive = {}

    awscc = {
      source = "hashicorp/awscc"
      version = "0.54.0"
    }
  }

  backend "s3" {
    key = "account"
  }

  required_version = "~> 1.2.9"
}

provider "aws" {
  region = var.terraform_backend_region
}

provider "aws" {
  region = "us-east-1"
  alias = "main"
}

provider "aws" {
  region = var.backup_region
  alias = "backup"
}

provider "aws" {
  region = "ca-central-1"
  alias = "ca-central-1"
}