# this is a simple way to package the automation scripts that do not have any dependencies but have code in multiple modules
# to package dependencies, we could either write our own packaging scripts (as we do for the ingest app), or, if we wanted to package automations through Terraform, we could use something like https://github.com/terraform-aws-modules/terraform-aws-lambda/blob/master/package.py (see https://github.com/terraform-aws-modules/terraform-aws-lambda/blob/master/package.tf too)
data "archive_file" "response_plans_automations" {
  type             = "zip"
  source_dir      = "./response_plans_automations"
  output_file_mode = "0666"
  output_path      = "../tmp/response_plans_automations.zip"
  exclude_symlink_directories = true
  excludes = concat(
    tolist(fileset("./response_plans_automations", "**/**.pyc")),
    tolist(fileset("./response_plans_automations", "**/**.tmpl")),
  )
}

resource "aws_s3_object" "response_plans_automations" {
  bucket = module.us-east-1_telemetry_artifacts.bucket_name
  key    = local.response_plan_attachment_name
  source = data.archive_file.response_plans_automations.output_path

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_ssm_document" "data_processing_dbt_query_execution_issue_response_plan_automation_document" {
  name          = "data_processing_dbt_query_execution_issue_response_plan_automation_document"
  document_type = "Automation"

  content = jsonencode({
    "description": templatefile("${path.module}/response_plans_automations/data_processing_dbt_query_execution_issue/doc.md", {}),
      "schemaVersion": "0.3",
      "assumeRole" : "{{AutomationAssumeRole}}",
      "parameters" : {
        "AutomationAssumeRole" : {
          "type" : "String"
        },
        "IncidentARN" : {
          "type" : "String"
        }
      }
      "mainSteps" : [
        {
          "name" : "get_incident_context",
          "action" : "aws:executeScript",
          "isEnd": false,
          "inputs" : {
            "Runtime" : "python3.8",
            "Handler" : "script_handler",
            "Script" : templatefile("${path.module}/response_plans_automations/get_incident_context.py", {}),
            "InputPayload": {
              "incident_arn": "{{ IncidentARN }}"
            }
          },
          "outputs": [
            {
              "Name": "account_name",
              "Selector": "$.Payload.account_name",
              "Type": "String"
            },
            {
              "Name": "environment_name",
              "Selector": "$.Payload.environment_name",
              "Type": "String"
            },
            {
              "Name": "alarm_name",
              "Selector": "$.Payload.alarm_name",
              "Type": "String"
            },
            {
              "Name": "alarm_type",
              "Selector": "$.Payload.alarm_type",
              "Type": "String"
            },
            {
              "Name": "sns_topic_arn",
              "Selector": "$.Payload.sns_topic_arn",
              "Type": "String"
            }
          ],
          "description": "Extract account name and environment name from incident record / Cloudwatch alarm name"
        },
        {
          "name": "select_matching_step",
          "action": "aws:branch",
          # setting this to true allows to end the DAG if no match is found (no need for a Default)
          "isEnd": false,
          "inputs": {
            "Choices": [
              {
                "NextStep": "get_dbt_logs_delay",
                "Variable": "{{ get_incident_context.alarm_type }}",
                "StringEquals": "dbt_failed_task"
              }
            ],
          },
          "description": "Select appropriate step depending on the alarm that triggered the incident"
        },
        {
          "name": "get_dbt_logs_delay",
          "action": "aws:sleep",
          "isEnd": false,
          "inputs": {
              "Duration":"PT10M"
          },
          "description": "Wait 10 minutes to allow all logs to be available in Cloudwatch logs Insights",
        },
        {
          "name": "get_dbt_logs",
          "action": "aws:executeScript",
          "isEnd": false,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "script_handler",
            "Script": templatefile("${path.module}/response_plans_automations/data_processing_dbt_query_execution_issue/get_dbt_logs.py", {}),
            "InputPayload": {
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
            }
          },
          "description": "Fetch DBT logs from Cloudwatch",
          "outputs": [
            {
              "Name": "logs_start_time",
              "Selector": "$.Payload.logs_start_time",
              "Type": "String"
            },
            {
              "Name": "logs_end_time",
              "Selector": "$.Payload.logs_end_time",
              "Type": "String"
            },
            {
              "Name": "ecs_task_arn",
              "Selector": "$.Payload.ecs_task_arn",
              "Type": "String"
            },
            {
              "Name": "errors",
              "Selector": "$.Payload.errors",
              "Type": "StringList"
            },
          ]
        },
        {
          "name": "publish_logs_to_slack",
          "action": "aws:executeScript",
          "isEnd": true,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "script_handler",
            "Script": templatefile("${path.module}/response_plans_automations/data_processing_dbt_query_execution_issue/publish_logs_to_slack.py", {}),
            "InputPayload": {
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
              "logs_start_time": "{{ get_dbt_logs.logs_start_time }}"
              "logs_end_time": "{{ get_dbt_logs.logs_end_time }}"
              "ecs_task_arn": "{{ get_dbt_logs.ecs_task_arn }}"
              "errors": "{{ get_dbt_logs.errors }}"
            }
          },
          "description": "Push errors to Slack channel",
        }
      ]
  })
}

resource "aws_ssm_document" "data_loss_response_plan_automation_document" {
  name          = "data_loss_response_plan_automation_document"
  document_type = "Automation"

  content = jsonencode(
    {
      "description": templatefile("${path.module}/response_plans_automations/data_loss/doc.md", {}),
      "schemaVersion": "0.3",
      "assumeRole" : "{{AutomationAssumeRole}}",
      "parameters" : {
        "AutomationAssumeRole" : {
          "type" : "String"
        },
        "IncidentARN" : {
          "type" : "String"
        }
      }
      "mainSteps" : [
        {
          "name" : "get_incident_context",
          "action" : "aws:executeScript",
          "isEnd": false,
          "inputs" : {
            "Runtime" : "python3.8",
            "Handler" : "script_handler",
            "Script" : templatefile("${path.module}/response_plans_automations/get_incident_context.py", {}),
            "InputPayload": {
              "incident_arn": "{{ IncidentARN }}"
            }
          },
          "outputs": [
            {
              "Name": "account_name",
              "Selector": "$.Payload.account_name",
              "Type": "String"
            },
            {
              "Name": "environment_name",
              "Selector": "$.Payload.environment_name",
              "Type": "String"
            },
            {
              "Name": "alarm_name",
              "Selector": "$.Payload.alarm_name",
              "Type": "String"
            },
            {
              "Name": "alarm_type",
              "Selector": "$.Payload.alarm_type",
              "Type": "String"
            },
            {
              "Name": "sns_topic_arn",
              "Selector": "$.Payload.sns_topic_arn",
              "Type": "String"
            },
            {
              "Name": "latest_alarm_state_change",
              "Selector": "$.Payload.latest_alarm_state_change",
              "Type": "StringMap"
            }
          ],
          "description": "Extract account name and environment name from incident record / Cloudwatch alarm name"
        },
        {
          "name": "select_matching_step",
          "action": "aws:branch",
          # setting this to true allows to end the DAG if no match is found (no need for a Default)
          "isEnd": false,
          "inputs": {
            "Choices": [
              {
                "NextStep": "get_422_errors_from_logs",
                "Variable": "{{ get_incident_context.alarm_type }}",
                "StringEquals": "telemetry_api_422_rate"
              }
            ],
#            "Default": "get_422_errors_from_logs"
          },
          "description": "Select appropriate step depending on the alarm that triggered the incident"
        },
        {
          "name": "get_422_errors_from_logs",
          "action": "aws:executeScript",
          "isEnd": false,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "script_handler",
            "Script": templatefile("${path.module}/response_plans_automations/data_loss/ingest_get_422_errors_automation.py", {}),
            "InputPayload": {
              "alarm_name": "{{ get_incident_context.alarm_name }}",
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
            }
          },
          "description": "Fetch latest 422 errors from Lambda logs",
          "outputs": [
            {
              "Name": "logs_start_time",
              "Selector": "$.Payload.logs_start_time",
              "Type": "String"
            },
            {
              "Name": "logs_end_time",
              "Selector": "$.Payload.logs_end_time",
              "Type": "String"
            },
            {
              "Name": "total_error_logs",
              "Selector": "$.Payload.total_error_logs",
              "Type": "Integer"
            },
            {
              "Name": "total_422_errors",
              "Selector": "$.Payload.total_422_errors",
              "Type": "Integer"
            },
            {
              "Name": "log_group_name",
              "Selector": "$.Payload.log_group_name",
              "Type": "String"
            },
            {
              "Name": "error_counts",
              "Selector": "$.Payload.error_counts",
              "Type": "StringList"
            },
          ]
        },
        {
          "name": "publish_422_errors_to_slack",
          "action": "aws:executeScript",
          "isEnd": true,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "script_handler",
            "Script": templatefile("${path.module}/response_plans_automations/data_loss/ingest_publish_422_errors_to_slack.py", {}),
            "InputPayload": {
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
              "logs_start_time": "{{ get_422_errors_from_logs.logs_start_time }}"
              "logs_end_time": "{{ get_422_errors_from_logs.logs_end_time }}"
              "total_error_logs": "{{ get_422_errors_from_logs.total_error_logs }}"
              "total_422_errors": "{{ get_422_errors_from_logs.total_422_errors }}"
              "log_group_name": "{{ get_422_errors_from_logs.log_group_name }}"
              "error_counts": "{{ get_422_errors_from_logs.error_counts }}"
            }
          },
          "description": "Push errors to Slack channel",
        }

      ]
    }
)
}


resource "aws_iam_role" "incident_manager_run_automation_role" {
  assume_role_policy = jsonencode(
    {
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "ssm-incidents.amazonaws.com"
            },
            "Action": "sts:AssumeRole",
            "Condition": {
                "ArnEquals": {
                    "aws:SourceArn": "arn:aws:ssm-incidents:*:${data.aws_caller_identity.current.account_id}:incident-record/*"
                }
            }
        }
    ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "incident_manager_run_automation_role" {
  role       = aws_iam_role.incident_manager_run_automation_role.name
  policy_arn = aws_iam_policy.incident_manager_run_automation_policy.arn
}

resource "aws_iam_policy" "incident_manager_run_automation_policy" {
  name        = "incident_manager_run_automation_policy"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "ssm:StartAutomationExecution",
            "Resource": [
                "arn:aws:ssm:*:899095441857:automation-definition/*:*",
                "arn:aws:ssm:*:899095441857:document/*:*",
                "arn:aws:ssm:*::automation-definition/*:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": "iam:PassRole",
            "Resource": aws_iam_role.automation_administration.arn,
            "Condition": {
                "StringEquals": {
                    "iam:PassedToService": "ssm.amazonaws.com"
                }
            }
        },
        {
            "Effect": "Allow",
            "Action": "sts:AssumeRole",
            "Resource": "arn:aws:iam::*:role/AWS-SystemsManager-AutomationExecutionRole",
            "Condition": {
                "StringEquals": {
                    "aws:CalledViaLast": "ssm.amazonaws.com"
                }
            }
        }
    ]
}
  )
}


# Test me manually with
# game_env get-incident-context 'arn:aws:ssm-incidents::899095441857:incident-record/phoenix_facing-data-not-ready-for-processing-response-plan/f8c79d1f-8ec3-dfd6-a05b-a835cc407cc0'
# and then
# aws ssm start-automation-execution --document-name data_not_ready_for_processing_response_plan_automation_document --target-locations Accounts=787838529362,Regions=us-east-1,ExecutionRoleName=AWS-SystemsManager-AutomationExecutionRole --parameters AutomationAssumeRole=arn:aws:iam::899095441857:role/AWS-SystemsManager-AutomationAdministrationRole,IncidentARN=arn:aws:ssm-incidents::899095441857:incident-record/phoenix_facing-data-not-ready-for-processing-response-plan/f8c79d1f-8ec3-dfd6-a05b-a835cc407cc0

locals {
  response_plan_attachment_name = "artifacts/response_plans_automations-${data.archive_file.response_plans_automations.output_sha256}.zip"
}


module "data_not_ready_for_processing_response_plan_automation_document" {
  source = "../modules/ssm-automation"

  name = "data_not_ready_for_processing_response_plan_automation_document_test"
  description = templatefile("${path.module}/response_plans_automations/data_not_ready_for_processing/doc.md", {})

  artifact_bucket_name = module.us-east-1_telemetry_artifacts.bucket_name
  s3_file_path = local.response_plan_attachment_name
  s3_file_checksum = data.archive_file.response_plans_automations.output_sha256

  steps_by_alarm_type = {
    "unknown_extra_fields_saved" = {
      script_handler = "data_not_ready_for_processing/ingest_get_extra_fields_logs.script_handler"
      inputs = {
        "analysts_slack_group_id" = var.analysts_slack_group_id
      }
      description = "Fetch info about extra fields in ingest app logs"
    }
  }
}


resource "aws_ssm_document" "data_not_ready_for_processing_response_plan_automation_document" {
  name          = "data_not_ready_for_processing_response_plan_automation_document"
  document_type = "Automation"

  attachments_source {
    key    = "SourceUrl"
    values = ["s3://${module.us-east-1_telemetry_artifacts.bucket_name}"]
  }

  content = jsonencode({
    "description": templatefile("${path.module}/response_plans_automations/data_not_ready_for_processing/doc.md", {}),
      "schemaVersion": "0.3",
      "assumeRole" : "{{AutomationAssumeRole}}",
      "parameters" : {
        "AutomationAssumeRole" : {
          "type" : "String"
        },
        "IncidentARN" : {
          "type" : "String"
        }
      }
      "files": {
        "${local.response_plan_attachment_name}": {
          "checksums": {
                "sha256": data.archive_file.response_plans_automations.output_sha256
            },
        }
      },
      "mainSteps" : [
        {
          "name" : "get_incident_context",
          "action" : "aws:executeScript",
          "isEnd": false,
          "inputs" : {
            "Runtime" : "python3.8",
            "Handler" : "script_handler",
            "Script" : templatefile("${path.module}/response_plans_automations/get_incident_context.py", {}),
            "InputPayload": {
              "incident_arn": "{{ IncidentARN }}"
            }
          },
          "outputs": [
            {
              "Name": "account_id",
              "Selector": "$.Payload.account_id",
              "Type": "String"
            },
            {
              "Name": "region",
              "Selector": "$.Payload.region",
              "Type": "String"
            },
            {
              "Name": "account_name",
              "Selector": "$.Payload.account_name",
              "Type": "String"
            },
            {
              "Name": "environment_name",
              "Selector": "$.Payload.environment_name",
              "Type": "String"
            },
            {
              "Name": "alarm_name",
              "Selector": "$.Payload.alarm_name",
              "Type": "String"
            },
            {
              "Name": "alarm_type",
              "Selector": "$.Payload.alarm_type",
              "Type": "String"
            },
            {
              "Name": "sns_topic_arn",
              "Selector": "$.Payload.sns_topic_arn",
              "Type": "String"
            },
            {
              "Name": "latest_alarm_state_change",
              "Selector": "$.Payload.latest_alarm_state_change",
              "Type": "StringMap"
            }
          ],
          "description": "Extract account name and environment name from incident record / Cloudwatch alarm name"
        },
        {
          "name": "select_matching_step",
          "action": "aws:branch",
          # setting this to true allows to end the DAG if no match is found (no need for a Default)
          "isEnd": false,
          "inputs": {
            "Choices": [
              {
                "NextStep": "ingest_get_extra_fields_logs_delay",
                "Variable": "{{ get_incident_context.alarm_type }}",
                "StringEquals": "unknown_extra_fields_saved"
              }
            ],
          },
          "description": "Select appropriate step depending on the alarm that triggered the incident"
        },
        {
          "name": "ingest_get_extra_fields_logs_delay",
          "action": "aws:sleep",
          "isEnd": false,
          "inputs": {
              # TODO this could depend on Firehose buffer time
              "Duration":"PT0M"
          },
          "description": "Wait 0 minutes",
        },
        {
          "name": "ingest_get_extra_fields_logs",
          "action": "aws:executeScript",
          "isEnd": false,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "data_not_ready_for_processing/ingest_get_extra_fields_logs.script_handler",
            "Attachment": local.response_plan_attachment_name
            "InputPayload": {
              "alarm_name": "{{ get_incident_context.alarm_name }}",
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
            }
          },
          "description": "Fetch Cloudwatch logs",
          "outputs": [
            {
              "Name": "counts_by_model",
              "Selector": "$.Payload.counts_by_model",
              "Type": "String"
            },
            {
              "Name": "log_group_name",
              "Selector": "$.Payload.log_group_name",
              "Type": "String"
            },
          ]
        },
        {
          "name": "ingest_publish_extra_field_errors_to_slack",
          "action": "aws:executeScript",
          "isEnd": true,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": "script_handler",
            "Script": templatefile("${path.module}/response_plans_automations/data_not_ready_for_processing/ingest_publish_extra_field_errors_to_slack.py", {}),
            "InputPayload": {
              "analysts_slack_group_id": var.analysts_slack_group_id,
              "account_id": "{{ get_incident_context.account_id }}",
              "region": "{{ get_incident_context.region }}",
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "incident_arn": "{{ IncidentARN }}",
              "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
              "counts_by_model": "{{ ingest_get_extra_fields_logs.counts_by_model }}"
              "log_group_name": "{{ ingest_get_extra_fields_logs.log_group_name }}"
            }
          },
          "description": "Push errors to Slack channel",
        }

      ]
  })
}
