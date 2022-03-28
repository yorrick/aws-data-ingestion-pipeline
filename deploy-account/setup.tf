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
    region = "ca-central-1"
  }

  required_version = ">=1.1.7"
}

provider "aws" {
  region = "ca-central-1"
}