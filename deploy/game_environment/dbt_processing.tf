module "dbt_processing" {
  count = var.create_ecs_resources ? 1 : 0
  source = "../modules/dbt-processing"

  region = var.environment_region
  ecs_task_iam_policies = [
    aws_iam_policy.read_phxlabs_ops_telemetry_artifacts[0].arn,
    aws_iam_policy.athena_glue_access.arn,
  ]
  kms_key_arn = aws_kms_alias.cloudwatch_log_group.arn
  account_name = data.terraform_remote_state.game_account.outputs.account_name
  environment_name = var.environment_name
  dbt_select = local.dbt_select

  vpc_id = aws_vpc.main.id
  subnets = [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id]
}

resource "aws_cloudwatch_metric_alarm" "alarm_failed_task" {
  count = var.create_ecs_resources ? 1 : 0
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-dbt_failed_task"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} DBT task failure"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace   = "HydraSkynet/TelemetryIngest"
  metric_name = "ECSTaskFailed"

  dimensions = {
    ClusterArn = module.dbt_processing[0].dbt_cluster_arn
    TaskDefinitionArn = module.dbt_processing[0].task_definition_arn
  }

  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_processing_failed_response_plan_arn] : [local.dev_data_processing_failed_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_policy" "read_phxlabs_ops_telemetry_artifacts" {
  count = var.create_ecs_resources ? 1 : 0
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
