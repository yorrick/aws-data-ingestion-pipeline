resource "aws_resourcegroups_group" "telemetry" {
  name = "${terraform.workspace}-telemetry"

  resource_query {
    query = jsonencode(
      {
        "ResourceTypeFilters": [
          "AWS::AllSupported"
        ],
        "TagFilters": [
          {
            "Key": "tf_workspace",
            "Values": [terraform.workspace]
          }
        ]
      }
    )
  }
}
