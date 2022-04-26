terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.4.0"
    }
    archive = {}
  }

  backend "s3" {
    bucket = "phxlabs-test-ops"
    key = "poc/account"
  }

  required_version = "~> 1.1.7"
}

provider "aws" {
  region = var.main_region
}

provider "aws" {
  region = "ca-central-1"
  alias = "ca-central-1"
}

provider "aws" {
  region = "us-east-1"
  alias = "us-east-1"
}
