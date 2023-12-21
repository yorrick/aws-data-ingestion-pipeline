locals {
  image = "${var.ops_account_id}.dkr.ecr.us-east-1.amazonaws.com/hydra-telemetry-aws-processing:3.10"
}

module "dbt_processing" {
  count = var.create_ecs_resources ? 1 : 0
  source = "../modules/dbt-processing"

  ecs_task_iam_policies = [
    aws_iam_policy.read_phxlabs_ops_telemetry_artifacts[0].arn,
    aws_iam_policy.athena_glue_access.arn,
  ]
  kms_key_arn = aws_kms_alias.cloudwatch_log_group.arn
  account_name = data.terraform_remote_state.game_account.outputs.account_name
  environment_name = var.environment_name
  dbt_select = local.dbt_select
  run_dbt_tests = var.run_dbt_tests
  schedule_expression = var.dbt_cron_schedule_expression

  vpc_id = aws_vpc.main.id
  # TODO rename subnet to private_with_internet_access
  subnets = [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id]
  image = local.image

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

locals {
  dbt_query_execution_monitoring_targets = var.create_ecs_resources ? toset(var.dbt_query_execution_monitoring_targets) : []
}

resource "aws_cloudwatch_metric_alarm" "dbt_query_execution_time_anomaly" {
  for_each      = local.dbt_query_execution_monitoring_targets

  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-dbt_query_execution_time_anomaly__table__${each.value}"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} DBT query execution time anomaly for table ${each.value}"

  comparison_operator = "GreaterThanUpperThreshold"
  datapoints_to_alarm = 1
  evaluation_periods  = 1
  threshold_metric_id = "dbt_query_execution_time__anomaly__detection"

  metric_query {
    id          = "max_dbt_query_execution_time"
    return_data = true

    metric {
      dimensions = {
        "unique_id" = "model.hydra_telemetry_aws_processing.${each.value}"
      }
      metric_name = "dbt_query_execution_time"
      namespace   = "HydraSkynet/TelemetryIngest"
      period      = var.default_monitoring_period_in_seconds
      stat        = "Maximum"
    }
  }

  metric_query {
    expression  = "ANOMALY_DETECTION_BAND(max_dbt_query_execution_time, 2)"
    id          = "dbt_query_execution_time__anomaly__detection"
    label       = "dbt_query_execution_time (expected)"
    return_data = true
  }

  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_processing_dbt_query_execution_issue_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_processing_dbt_query_execution_issue_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-processing"
    alarm_type  = "dbt_query_execution_time_anomaly__table__${each.value}"
  }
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

  alarm_actions = contains(keys(local.response_plans["data_processing_dbt_query_execution_issue_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_processing_dbt_query_execution_issue_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-processing"
    alarm_type  = "dbt_failed_task"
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
