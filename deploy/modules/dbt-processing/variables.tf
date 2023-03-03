variable "region" {
  description = "Region resources are going to be provisioned into"
}

variable "ecs_task_iam_policies" {
  type = list(string)
  description = "ARNs of policies to associate to ECS task role"
}

variable "kms_key_arn" {
  description = "ARN of KMS key to use for logs"
}

variable "subnets" {
  description = "Ids of subnets to use to run DBT into"
  type = list(string)
}

variable "vpc_id" {
  description = "Id of VPC to use to run DBT into"
  type = string
}

variable "product_name" {
  description = "Name of product, used for default DBT select value"
}

variable "image" {
  description = "Docker image to run"
  default = "899095441857.dkr.ecr.us-east-1.amazonaws.com/python:3.10.10-slim-bullseye"
}

variable "account_name" {
  description = "Name of account, used to get the name of packaged app on S3"
  type = string
}

variable "environment_name" {
  description = "Name of environment, used to get the name of packaged app on S3"
  type = string
}
