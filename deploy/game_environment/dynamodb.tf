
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

  point_in_time_recovery {
    enabled = true
  }

  stream_enabled = true
  deletion_protection_enabled = true

  # TODO forbid writes to replica as it's only there for backup purposes
  # TODO forbid deletes to replica using an SCP
  replica {
    point_in_time_recovery = true
    propagate_tags         = true
    region_name            = data.aws_region.backup.name
  }

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}
