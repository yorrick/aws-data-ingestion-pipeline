variable "account_name" {
  description = "Logical name of account, such as insights-dev"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "supported_pipeline_regions" {
  description = "Regions where pipelines can be deployed (where artifacts - lambda layers and lambda code - are published)"
  type = set(string)
  default = [
    "ca-central-1",
    "us-east-1"
  ]
}
