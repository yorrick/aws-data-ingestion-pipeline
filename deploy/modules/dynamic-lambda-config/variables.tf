variable "ops_account_id" {
  description = "The AWS account ID for the Ops account"
  type = string
}

variable "environment_region" {
  description = "The AWS region for the environment"
  type = string
}

variable "account_id" {
  description = "The AWS account ID for the environment"
  type = string
}

variable "ssm_parameter_name" {
  description = "The ARN of the SSM parameter to store the configuration in"
  type = string
}

variable "ssm_parameter_version" {
  description = "The version of the SSM parameter"
  type = string
}

variable "appconfig_application_name" {
  description = "The name of the AppConfig application"
  type = string
}

variable "appconfig_environment_name" {
  description = "The name of the AppConfig environment"
  type = string
}

variable "appconfig_configuration_name" {
  description = "The name of the AppConfig configuration"
  type = string
}
