# By default, all accounts can be read by the analytics account.
# actual resources per-pipeline are controlled by the game_env resources.
resource "aws_glue_resource_policy" "allow_analytics_catalog_access" {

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
            local.analytics_sso_admin_role_arn,
            local.hex_user_arn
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