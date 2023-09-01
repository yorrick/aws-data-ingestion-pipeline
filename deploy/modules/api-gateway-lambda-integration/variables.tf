variable "api_id" {
  type = string
  description = "The ID of the API to which you want to add a route"
}

variable "resource_id" {
  type = string
  description = "The ID of the parent resource under which you want to create this resource"
}

variable "http_method" {
  type = string
  description = "The HTTP method for the route"
}

variable "lambda_invoke_arn" {
  type = string
  description = "The ARN of the Lambda function to invoke"
}
