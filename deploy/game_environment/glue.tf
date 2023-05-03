
resource "aws_glue_resource_policy" "allow_analytics_catalog_access" {

  count = var.allow_analytics_qs_access ? 1 : 0

  policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
      {
        "Effect" : "Allow",

        "Principal": {
          "AWS": [
            local.analytics_qs_role_arn,
            local.analytics_power_user_role_arn,
            local.analytics_sso_admin_role_arn
          ]
        },

        "Action": [
            "glue:SearchTables",
            "glue:GetDatabase",
            "glue:GetPartition",
            "glue:GetTables",
            "glue:GetDatabases",
            "glue:GetTable",
            "glue:GetPartitions"
        ],

        "Resource" : [
            "arn:aws:glue:us-east-1:${local.curr_acct_id}:catalog",
            "arn:aws:glue:us-east-1:${local.curr_acct_id}:database/*",
            "arn:aws:glue:us-east-1:${local.curr_acct_id}:table/*"
        ]
      }
    ]
  }
)


}