resource "aws_dynamodb_table" "model_version" {
  name           = "${replace(terraform.workspace, "_", "-")}-model_version"
  billing_mode   = "PAY_PER_REQUEST"

  hash_key       = "event_name"
  range_key      = "version"

  attribute {
    name = "event_name"
    type = "S"
  }

  attribute {
    name = "version"
    type = "S"
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}
