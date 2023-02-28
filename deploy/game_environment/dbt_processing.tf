module "dbt_processing" {
  source = "../modules/dbt-processing"

  region = var.environment_region
  ecs_task_iam_policies = [
    aws_iam_policy.read_phxlabs_ops_telemetry_artifacts.arn,
    aws_iam_policy.athena_glue_access.arn,
  ]
  kms_key_arn = aws_kms_alias.cloudwatch_log_group.arn
  product_name = var.product_name

  vpc_id = aws_vpc.main.id
  subnets = [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id]
}

resource "aws_iam_policy" "read_phxlabs_ops_telemetry_artifacts" {
  name = "${terraform.workspace}-read_phxlabs_ops_telemetry_artifacts"

  policy = jsonencode(
    {
      "Statement": [
          {
              "Action": [
                  "s3:GetObject",
                  "s3:GetObjectVersion",
                  "s3:ListBucket"
              ],
              "Effect": "Allow",
              "Resource": [
                  "arn:aws:s3:::${var.artifacts_bucket_prefix}.${data.aws_region.current.name}",
                  "arn:aws:s3:::${var.artifacts_bucket_prefix}.${data.aws_region.current.name}/*"
              ]
          },
          {
              "Action": [
                  "kms:Decrypt*",
                  "kms:Describe*"
              ],
              "Effect": "Allow",
              "Resource": [
                  "arn:aws:kms:${var.environment_region}:${var.ops_account_id}:key/*"
              ]
          }
      ],
      "Version": "2012-10-17"
    }
  )
}
