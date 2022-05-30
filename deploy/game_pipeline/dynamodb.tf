resource "aws_dynamodb_table" "model" {
  name           = "${terraform.workspace}-model_version"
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

  attribute {
    name = "alias"
    type = "S"
  }

  global_secondary_index {
    name               = "model_current_versions"
    # alias = current for current version, and alias = version for other versions, so that data is not too skewed
    hash_key           = "alias"
    range_key          = "event_name"
    projection_type    = "ALL"
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}