
locals {
  table_name = "${replace(terraform.workspace, "_", "-")}-model_version"
}

resource "aws_dynamodb_table" "model_version" {
  name           = local.table_name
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

  # When you delete a table that has point-in-time recovery enabled, DynamoDB automatically creates a backup snapshot called a system backup and retains it for 35 days (at no additional cost).
  # https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/PointInTimeRecovery_Howitworks.html
  point_in_time_recovery {
    enabled = true
  }

  stream_enabled = true
  deletion_protection_enabled = true

  replica {
    point_in_time_recovery = true
    propagate_tags         = true
    region_name            = data.aws_region.backup.name
  }

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}
