
resource "aws_appconfig_application" "ingest_api" {
  name        = var.appconfig_application_name
  description = "Ingest API Application"

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_appconfig_environment" "ingest_api_main" {
  name           = var.appconfig_environment_name
  description    = "Main environment for Ingest API"
  application_id = aws_appconfig_application.ingest_api.id

#  monitor {
#    alarm_arn      = aws_cloudwatch_metric_alarm.app_config_lambda_log_errors.arn
#    alarm_role_arn = aws_iam_role.appconfig_monitoring_role.arn
#  }

  tags = {
    environment = terraform.workspace
  }
}

## Commented because rollbacks do not play well with TF, since TF thinks everything has been applied whereas it's not (which means we should probably handle this outside of TF, through CI/CD for instance, and commit that too)
#locals {
#  lambda_log_errors_metric_name = "${terraform.workspace}-telemetry_lambda_errors"
#}
#
#resource "aws_cloudwatch_log_metric_filter" "app_config_lambda_log_errors" {
#  name           = "${terraform.workspace}-app_config_lambda_log_errors"
#  pattern        = "{ ($.levelname = \"ERROR\") }"
#  log_group_name = aws_cloudwatch_log_group.telemetry_lambda.name
#
#  metric_transformation {
#    name      = local.lambda_log_errors_metric_name
#    namespace = "HydraSkynet/TelemetryIngest"
#    value     = "1"
#  }
#}
#
#resource "aws_cloudwatch_metric_alarm" "app_config_lambda_log_errors" {
#  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-app_config_lambda_log_errors"
#  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Alarm used by AppConfig to monitor lambda failures and trigger a rollback if needed"
#  comparison_operator = "GreaterThanThreshold"
#  evaluation_periods  = 1
#
#  namespace   = "HydraSkynet/TelemetryIngest"
#  metric_name = local.lambda_log_errors_metric_name
#
#  period                    = 60
#  statistic                 = "Sum"
#  threshold                 = 0
#  insufficient_data_actions = []
#  treat_missing_data        = "notBreaching"
#
#  tags = {
#    environment = terraform.workspace
#  }
#}
#
#resource "aws_iam_role" "appconfig_monitoring_role" {
#  name = "${terraform.workspace}-appconfig_monitoring_role"
#
#  assume_role_policy = jsonencode({
#    "Version" : "2012-10-17",
#    "Statement" : [
#      {
#        "Effect" : "Allow",
#        "Principal" : {
#          "Service" : "appconfig.amazonaws.com"
#        },
#        "Action" : "sts:AssumeRole"
#      }
#    ]
#  })
#}
#
#resource "aws_iam_role_policy_attachment" "appconfig_monitoring_role" {
#  policy_arn = aws_iam_policy.appconfig_monitoring_role.arn
#  role       = aws_iam_role.appconfig_monitoring_role.name
#}
#
#resource "aws_iam_policy" "appconfig_monitoring_role" {
#  name   = "${terraform.workspace}-appconfig_monitoring_role"
#  policy = jsonencode({
#    "Version" : "2012-10-17",
#    "Statement" : [
#      {
#        "Effect" : "Allow",
#        "Action" : [
#          "cloudwatch:DescribeAlarms"
#        ],
#        "Resource" : "*",
#        "Condition" : {
#          "StringEquals" : { "aws:ResourceTag/tf_workspace" : terraform.workspace }
#        }
#      }
#    ]
#  })
#}


# AppConfig does not support resource policies, so we need to use a role to allow the lambda to access the configuration
resource "aws_iam_role" "app_versions" {
  name = "${terraform.workspace}-app_versions"

  assume_role_policy = jsonencode({
    "Version" : "2012-10-17",
    "Statement" : [
      {
        "Effect" : "Allow",
        "Principal" : {
          "AWS": "arn:aws:iam::${var.ops_account_id}:root"
        },
        "Action" : "sts:AssumeRole"
      }
    ]
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "app_versions" {
  policy_arn = aws_iam_policy.app_versions.arn
  role       = aws_iam_role.app_versions.name
}

resource "aws_iam_policy" "app_versions" {
    name   = "${terraform.workspace}-app_versions"
    policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "appconfig:StartConfigurationSession",
                "appconfig:GetLatestConfiguration",
            ],
            "Resource": [
              "arn:aws:appconfig:${var.environment_region}:${var.account_id}:application/${aws_appconfig_application.ingest_api.id}/environment/${aws_appconfig_environment.ingest_api_main.environment_id}/configuration/*"
            ]
        },
    ]
})

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}


resource "aws_iam_role" "ingest_api_appconfig_retrieval_role" {
  name = "${terraform.workspace}-ingest_api_appconfig_retrieval_role"

  assume_role_policy = jsonencode({
    "Version" : "2012-10-17",
    "Statement" : [
      {
        "Effect" : "Allow",
        "Principal" : {
          "Service" : "appconfig.amazonaws.com"
        },
        # avoid confused deputy problem https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html, "Cross-service confused deputy prevention"
        "Condition": {
          "ArnLike": {
            "aws:SourceArn": "arn:aws:appconfig:${var.environment_region}:${var.account_id}:application/*/configurationprofile/*"
          }
        }
        "Action" : "sts:AssumeRole"
      }
    ]
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "ingest_api_appconfig_retrieval_role" {
  policy_arn = aws_iam_policy.ingest_api_appconfig_retrieval_role.arn
  role       = aws_iam_role.ingest_api_appconfig_retrieval_role.name
}

resource "aws_iam_policy" "ingest_api_appconfig_retrieval_role" {
  name   = "${terraform.workspace}-ingest_api_appconfig_retrieval_role"

  policy = jsonencode({
    "Version" : "2012-10-17",
    "Statement" : [
      {
        "Effect" : "Allow",
        "Action" : [
          "ssm:GetParameter",
        ],
        "Resource" : "arn:aws:ssm:${var.environment_region}:${var.account_id}:parameter${var.ssm_parameter_name}"
      }
    ]
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}


resource "aws_appconfig_configuration_profile" "ingest_api" {
  name               = var.appconfig_configuration_name
  application_id     = aws_appconfig_application.ingest_api.id
  description        = "Configuration profile for Ingest API (${terraform.workspace})"
  # AppConfig hosted configuration, Systems Manager (SSM) document, an SSM Parameter Store parameter, or an Amazon S3 object
  # hosted configuration generates TF changes for each apply (see https://github.com/hashicorp/terraform-provider-aws/issues/20273)
  location_uri       = "ssm-parameter://${var.ssm_parameter_name}"
  retrieval_role_arn = aws_iam_role.ingest_api_appconfig_retrieval_role.arn

  validator {
    type = "JSON_SCHEMA"
    content = jsonencode({
      "$schema" : "http://json-schema.org/draft-04/schema#",
      "type" : "object",
      "additionalProperties" : false,
      "properties" : {
        "model_lock" : {
          "type" : "object",
          "additionalProperties" : false,
          "properties" : {
            "enabled" : {
              "type" : "boolean"
            }
          },
          "required" : [
            "enabled"
          ]
        },
        "model_validation" : {
          "type" : "object",
          "additionalProperties" : false,
          "properties" : {
            "allow_extra_fields" : {
              "type" : "boolean"
            }
          },
          "required" : [
            "allow_extra_fields"
          ]
        },
        "logging": {
          "type": "object",
          "additionalProperties": false,
          "properties": {
            "error_logging_mode": {
              "type": "string",
              "enum": [
                "ALWAYS",
                "ONLY_IF_XRAY_SAMPLED",
              ]
            },
            "log_level": {
              "type": "string",
              "enum": [
                "DEBUG",
                "INFO",
                "WARNING",
                "ERROR",
                "CRITICAL"
              ]
            }
          },
          "required": [
              "log_level"
          ]
        },
        "models_ttl_in_seconds" : {
          "type" : "integer",
          "minimum" : 0
        },
        "allow_event_id_override" : {
          "type" : "boolean"
        },
        "kinesis_config" : {
          "type" : "object",
          "additionalProperties" : false,
            "properties" : {
              "kinesis_retries_stop_after_in_seconds" : {
                "type" : "integer",
                "minimum" : 0,
                "maximum" : 20
              },
              "kinesis_max_records_per_put" : {
                "type" : "integer",
                "minimum" : 1,
                "maximum" : 500
              },
              "aggregated_record_max_size_in_bytes" : {
                "type" : "integer",
                # 0 disables record aggregation
                "minimum" : 0,
                "maximum" : 1048576
              },
            },
        }
      },
      "required" : [
        "model_lock",
        "logging",
        "models_ttl_in_seconds",
        "allow_event_id_override",
        "kinesis_config",
        "model_validation",
      ]
    })
  }

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_appconfig_deployment_strategy" "all_at_once" {
  name                           = "${terraform.workspace}-all_at_once"
  description                    = "All at once, no bake time (means no monitoring of cloudwatch alarms and no automatic rollback)"
  # if we gradually deploy the new config, then AppConfig will choose which config version to return to each client depending on the client id (for lambda, it's the lambda instance id)
  deployment_duration_in_minutes = 0
  # when deploying with TF, TF does not wait for bake time to finish
  # if an other deployment is baking, then TF will be blocked until the bake time is finished
#  final_bake_time_in_minutes     = ((aws_cloudwatch_metric_alarm.app_config_lambda_log_errors.evaluation_periods * aws_cloudwatch_metric_alarm.app_config_lambda_log_errors.period) / 60) * 2
  final_bake_time_in_minutes     = 0
  growth_factor                  = 100
  growth_type                    = "LINEAR"
  replicate_to                   = "NONE"

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_appconfig_deployment" "ingest_api" {
  application_id           = aws_appconfig_application.ingest_api.id
  configuration_profile_id = aws_appconfig_configuration_profile.ingest_api.configuration_profile_id
  configuration_version    = var.ssm_parameter_version
  deployment_strategy_id   = aws_appconfig_deployment_strategy.all_at_once.id
  environment_id           = aws_appconfig_environment.ingest_api_main.environment_id

  tags = {
    environment = terraform.workspace
  }
}