terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = ">=4.4.0"
    }
    archive = {}
  }

  backend "local" {
    path = ".state/telemetry-poc.tf"
  }

  required_version = ">=1.1.7"
}

provider "aws" {
  region = "us-east-1"
}