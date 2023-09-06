resource "aws_resourcegroups_group" "ingest" {
  name = "ingest-${terraform.workspace}"

  resource_query {
    query = jsonencode(
      {
        "ResourceTypeFilters": [
          "AWS::AllSupported"
        ],
        "TagFilters": [
          {
            "Key": "application",
            "Values": ["hydra-telemetry-aws-ingest"]
          },
          {
            "Key": "environment",
            "Values": [terraform.workspace]
          }
        ]
      }
    )
  }

  tags = {
    "application" = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_resourcegroups_group" "processing" {
  name = "processing-${terraform.workspace}"

  resource_query {
    query = jsonencode(
      {
        "ResourceTypeFilters": [
          "AWS::AllSupported"
        ],
        "TagFilters": [
          {
            "Key": "application",
            "Values": ["hydra-telemetry-aws-processing"]
          },
          {
            "Key": "environment",
            "Values": [terraform.workspace]
          }
        ]
      }
    )
  }

  tags = {
    "application" = "hydra-telemetry-aws-processing"
  }
}

resource "aws_resourcegroups_group" "global" {
  name = "global-${terraform.workspace}"

  resource_query {
    query = jsonencode(
      {
        "ResourceTypeFilters": [
          "AWS::AllSupported"
        ],
        "TagFilters": [
          {
            "Key": "application",
            "Values": ["hydra-telemetry-aws-global"]
          },
          {
            "Key": "environment",
            "Values": [terraform.workspace]
          }
        ]
      }
    )
  }

  tags = {
    "application" = "hydra-telemetry-aws-global"
  }
}

