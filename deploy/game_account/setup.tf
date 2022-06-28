terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.20.1"
    }
    archive = {}
  }

  backend "s3" {
    key = "account"
  }

  required_version = "~> 1.1.7"
}

provider "aws" {
  region = var.terraform_backend_region
}

provider "aws" {
  region = "ca-central-1"
  alias = "ca-central-1"
}

provider "aws" {
  region = "us-east-1"
  alias = "us-east-1"
}
