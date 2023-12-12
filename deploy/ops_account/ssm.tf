resource "aws_ssm_service_setting" "customer_script_log_destination" {
  setting_id    = "arn:aws:ssm:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:servicesetting/ssm/automation/customer-script-log-destination"
  setting_value = "CloudWatch"
}

resource "aws_ssm_service_setting" "customer_script_log_group_name" {
  setting_id    = "arn:aws:ssm:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:servicesetting/ssm/automation/customer-script-log-group-name"
  setting_value = "/aws/ssm/automation/executeScript"
}

resource "aws_ssm_parameter" "extra_whitelisted_ips" {
  count = length(var.extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/account/terraform_variables/extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.extra_whitelisted_ips)

  tags = {
    environment = terraform.workspace
  }
}

resource "awscc_ssmincidents_response_plan" "security_hub_finding_response_plan" {
  incident_template = {
    impact = 4
    title = "security-hub-finding-response-plan"
    summary = templatefile("${path.module}/response_plans/security_hub_finding_response_plan.md.tmpl", {
      region = data.aws_region.main.name
      aggregator_name = aws_config_configuration_aggregator.organization.name
      macie_athena_schema = aws_athena_database.macie_results.name
      macie_athena_table = aws_glue_catalog_table.maciedetail_all_jobs.name
    })
    # By default, Incident Manager automatically deduplicates multiple incidents created by the same Amazon CloudWatch alarm or Amazon EventBridge event. You don't have to enter your own deduplication string to prevent duplication for these resource types.
    # https://docs.aws.amazon.com/incident-manager/latest/userguide/response-plans.html
    # dedupe_string = "security-hub-finding-response-plan"
  }

  display_name = "Security hub finding"
  name = "security-hub-finding-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn["operations"]]
  }

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "organization_ops_monitoring_failure_response_plan" {
  incident_template = {
    impact = 4
    title = "organization-external-integration-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/organization-ops-monitoring-failure-response-plan.md.tmpl", {
      wafrulesdb_firehose_delivery_stream_name = aws_kinesis_firehose_delivery_stream.wafrulesdb.name
    })
  }

  display_name = "Organization ops monitoring failure response plan"
  name = "organization-ops-monitoring-failure-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn["operations"]]
  }

  engagements = [local.default_escalation_plan]
}




locals {
  topic_arn = {
    "operations" = module.chatbot_channels.sns_topic_arns["liveops-operations-alerts"]
    "internal" = module.chatbot_channels.sns_topic_arns["liveops-internal-alerts"]
    "phoenix_facing" = module.chatbot_channels.sns_topic_arns["liveops-phoenix-facing-alerts"]
    "client_facing" = module.chatbot_channels.sns_topic_arns["liveops-client-facing-alerts"]
  }
}

resource "awscc_ssmincidents_response_plan" "data_processing_dbt_query_execution_issue_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-data-processing-dbt-query-execution-issue-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_dbt_query_execution_issue_response_plan.md.tmpl", {
    })
  }

  display_name = "${each.value} data processing dbt query execution issue"
  name = "${each.value}-data-processing-dbt-query-execution-issue-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "data_not_ready_for_processing_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-data-not-ready-for-processing-response-plan"
    summary = templatefile("${path.module}/response_plans/data_not_ready_for_processing_response_plan.md.tmpl", {
    })
  }

  display_name = "${each.value} data not ready for processing"
  name = "${each.value}-data-not-ready-for-processing-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "service_degradation_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-service-degradation-response-plan"
    summary = templatefile("${path.module}/response_plans/service_degradation_response_plan.md.tmpl", {
    })
  }

  display_name = "${each.value} service degradation"
  name = "${each.value}-service-degradation-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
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
            "Script" : templatefile("${path.module}/response_plans_automations/data_loss/ingest_get_incident_context.py", {}),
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
              "Name": "alarm_suffix",
              "Selector": "$.Payload.alarm_suffix",
              "Type": "String"
            },
            {
              "Name": "sns_topic_arn",
              "Selector": "$.Payload.sns_topic_arn",
              "Type": "String"
            }
          ],
          "description": "Extract account name and environment name from incident record / Clouwatch alarm name"
        },
        {
          "name": "select_matching_step",
          "action": "aws:branch",
          # setting this to true allows to end the DAG if no match is found (no need for a Default)
          "isEnd": true,
          "inputs": {
            "Choices": [
              {
                "NextStep": "get_422_errors_from_logs",
                "Variable": "{{ get_incident_context.alarm_suffix }}",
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
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
            }
          },
          "description": "Fetch latest 422 errors from Lambda logs, using X-Ray traces",
          "outputs": [
            {
              "Name": "errors",
              "Selector": "$.Payload.errors",
              "Type": "StringList"
            },
            {
              "Name": "xray_traces",
              "Selector": "$.Payload.xray_traces",
              "Type": "StringList"
            }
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
              "errors": "{{ get_422_errors_from_logs.errors }}"
              "xray_traces": "{{ get_422_errors_from_logs.xray_traces }}"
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


resource "awscc_ssmincidents_response_plan" "data_loss_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-data-loss-response-plan"
    summary = templatefile("${path.module}/response_plans/data_loss_response_plan.md.tmpl", {
      athena_schema = aws_athena_database.wafrulesdb.name
      athena_table = aws_glue_catalog_table.wafrules.name
    })
  }

  display_name = "${each.value} data loss"
  name = "${each.value}-data-loss-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  actions = [
    {
      ssm_automation = {
        document_name = aws_ssm_document.data_loss_response_plan_automation_document.name
        role_arn = aws_iam_role.incident_manager_run_automation_role.arn
        document_version = "$DEFAULT"
        # https://docs.aws.amazon.com/incident-manager/latest/userguide/runbooks.html#runbooks-parameters
        dynamic_parameters = [
          {
            key = "IncidentARN"
            value = {
              variable = "INCIDENT_RECORD_ARN"
            }
          },
          # InvolvedResources key does not work/is not supported
#          {
#            key = "InvolvedResources"
#            value = {
               # this does not work
#              variable = "INVOLVED_RESOURCES"
#            }
#          }
        ]
        parameters = [
          {
            key = "AutomationAssumeRole"
            values = [aws_iam_role.automation_administration.arn]
          },
          # ExecutionRoleName is only used for Target Locations (Multi-Region Mode), when you need to specify a Target Location (AWS Region, Account,OU). By default when you insert the Automation Document into incident Manager Runbook, only Simple Mode is supported, as you cannot specify the Target Locations (Where you can specify the ExecutionRoleName Parameter).
          # AWS-SystemsManager-AutomationExecutionRole role is used by default
#          {
#            key = "ExecutionRoleName"
#            values = ["AWS-SystemsManager-AutomationExecutionRole"]
#          }
        ]
        target_account = "IMPACTED_ACCOUNT"
      }
    }
  ]

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "data_processing_failed_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-data-processing-failed-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_failed_response_plan.md.tmpl", {
    })
  }

  display_name = "Prod data processing failed"
  name = "${each.value}-data-processing-failed-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "external_integration_failure_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-external-integration-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/external-integration-failure-response-plan.md.tmpl", {
    })
  }

  display_name = "${each.value} external integration failure"
  name = "${each.value}-external-integration-failure-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "liveops_integrations_failure_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-liveops-integrations-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/liveops-integrations-failure-response-plan.md.tmpl", {
    })
  }

  display_name = "${each.value} liveops integrations failure"
  name = "${each.value}-liveops-integrations-failure-response-plan"

  chat_channel = {
    chatbot_sns = [local.topic_arn[each.key]]
  }

  engagements = [local.default_escalation_plan]
}
