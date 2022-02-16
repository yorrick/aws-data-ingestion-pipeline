terraform {
  required_providers {
    google = {
      source = "hashicorp/aws"
    }
  }

  backend "local" {
    path = ".state/telemetry-poc.tf"
  }

  required_version = "1.1.5"
}

provider "aws" {
  region = "us-east-1"
}