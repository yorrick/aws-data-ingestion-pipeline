variable "name" {
  description = "The name of the SSM document."
}

variable "artifact_bucket_name" {
  description = "The name of the S3 bucket where the automation document artifact is stored."
}

variable "description" {
  description = "The description of the SSM document."
}

variable "s3_file_path" {
  description = "The path to the S3 file containing the automation document."
}

variable "s3_file_checksum" {
  description = "The checksum of the S3 file containing the automation document."
}

variable "steps_by_alarm_type" {
  description = "A map of alarm types to the steps that should be executed for each alarm type."
  type = map(object({
    script_handler = string
    inputs = map(string)
    description = string
  }))
}

locals {
  get_incident_context_step = {
    "name" : "get_incident_context",
    "action" : "aws:executeScript",
    "isEnd": false,
    "inputs" : {
      "Runtime" : "python3.8",
      "Handler" : "get_incident_context",
      "Script" : templatefile("${path.module}/get_incident_context.py", {}),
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
        "Name": "response_plan_arn",
        "Selector": "$.Payload.response_plan_arn",
        "Type": "String"
      },
      {
        "Name": "response_plan_display_name",
        "Selector": "$.Payload.response_plan_display_name",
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
    "description": "Extract context from the incident ARN"
  }

  no_matching_step = {
    "name": "no_matching_step",
    "action": "aws:executeScript",
    "isEnd": true,
    "inputs": {
      "Runtime": "python3.8",
      "Handler": "no_matching_step",
      "Script" : templatefile("${path.module}/get_incident_context.py", {}),
      "InputPayload": {
        "incident_arn": "{{ IncidentARN }}",
        "account_id": "{{ get_incident_context.account_id }}",
        "region": "{{ get_incident_context.region }}",
        "account_name": "{{ get_incident_context.account_name }}",
        "environment_name": "{{ get_incident_context.environment_name }}"
        "response_plan_arn": "{{ get_incident_context.response_plan_arn }}",
        "response_plan_display_name": "{{ get_incident_context.response_plan_display_name }}",
        "alarm_name": "{{ get_incident_context.alarm_name }}",
        "alarm_type": "{{ get_incident_context.alarm_type }}",
        "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
        "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
      }
    },
    "description": "No matching step found"
  }

  select_matching_step = {
    "name": "select_matching_step",
    "action": "aws:branch",
    "isEnd": false,
    "inputs": {
      "Choices": [
        for alarm_type, step in var.steps_by_alarm_type : {
          "NextStep": alarm_type,
          "Variable": "{{ get_incident_context.alarm_type }}",
          "StringEquals": alarm_type
        }
      ],
      "Default": "no_matching_step"
    },
    "description": "Select appropriate step depending on the alarm that triggered the incident"
  }


}



resource "aws_ssm_document" "automation_document" {
  name          = var.name
  document_type = "Automation"

  attachments_source {
    key    = "SourceUrl"
    values = ["s3://${var.artifact_bucket_name}"]
  }

  content = jsonencode({
    "description": var.description,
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
        "${var.s3_file_path}": {
          "checksums": {
                "sha256": var.s3_file_checksum
            },
        }
      },
      "mainSteps" : concat([
        local.get_incident_context_step,
        local.select_matching_step,
      ], [
        for alarm_type, step in var.steps_by_alarm_type : {
          "name": alarm_type,
          "action": "aws:executeScript",
          "isEnd": false,
          "inputs": {
            "Runtime": "python3.8",
            "Handler": step.script_handler,
            "Attachment": var.s3_file_path,
            "InputPayload": merge(step.inputs, {
              "incident_arn": "{{ IncidentARN }}",
              "account_id": "{{ get_incident_context.account_id }}",
              "region": "{{ get_incident_context.region }}",
              "account_name": "{{ get_incident_context.account_name }}",
              "environment_name": "{{ get_incident_context.environment_name }}"
              "response_plan_arn": "{{ get_incident_context.response_plan_arn }}",
              "response_plan_display_name": "{{ get_incident_context.response_plan_display_name }}",
              "alarm_name": "{{ get_incident_context.alarm_name }}",
              "alarm_type": "{{ get_incident_context.alarm_type }}",
              "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
              "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
            })
          },
          "description": step.description,
        }
      ])

#        dynamic "step" {
#          for_each = var.steps_by_alarm_type
#          content {
#            name = step.value.script_handler
#            action = "aws:executeScript"
#            isEnd = false
#            inputs = {
#              "Runtime": "python3.8",
#              "Handler": step.value.script_handler,
#              "Attachment": var.s3_file_path,
#              "InputPayload": {
#                "alarm_name": "{{ get_incident_context.alarm_name }}",
#                "account_name": "{{ get_incident_context.account_name }}",
#                "environment_name": "{{ get_incident_context.environment_name }}"
#                "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
#              }
#            }
#            description = "Fetch Cloudwatch logs"
#          }
#        },
#        {
#          "name": "unknown_extra_fields_saved",
#          "action": "aws:executeScript",
#          "isEnd": false,
#          "inputs": {
#            "Runtime": "python3.8",
#            "Handler": "data_not_ready_for_processing/ingest_get_extra_fields_logs.script_handler",
#            "Attachment": var.s3_file_path
#            "InputPayload": {
#              "alarm_name": "{{ get_incident_context.alarm_name }}",
#              "account_name": "{{ get_incident_context.account_name }}",
#              "environment_name": "{{ get_incident_context.environment_name }}"
#              "latest_alarm_state_change": "{{ get_incident_context.latest_alarm_state_change }}"
#            }
#          },
#          "description": "Fetch Cloudwatch logs",
#          "outputs": [
#            {
#              "Name": "counts_by_model",
#              "Selector": "$.Payload.counts_by_model",
#              "Type": "String"
#            },
#            {
#              "Name": "log_group_name",
#              "Selector": "$.Payload.log_group_name",
#              "Type": "String"
#            },
#          ]
#        },
#        {
#          "name": "ingest_publish_extra_field_errors_to_slack",
#          "action": "aws:executeScript",
#          "isEnd": true,
#          "inputs": {
#            "Runtime": "python3.8",
#            "Handler": "script_handler",
#            "Script": templatefile("${path.module}/response_plans_automations/data_not_ready_for_processing/ingest_publish_extra_field_errors_to_slack.py", {}),
#            "InputPayload": {
##              "analysts_slack_group_id": var.analysts_slack_group_id,
#              "account_id": "{{ get_incident_context.account_id }}",
#              "region": "{{ get_incident_context.region }}",
#              "account_name": "{{ get_incident_context.account_name }}",
#              "environment_name": "{{ get_incident_context.environment_name }}"
#              "incident_arn": "{{ IncidentARN }}",
#              "sns_topic_arn": "{{ get_incident_context.sns_topic_arn }}",
#              "counts_by_model": "{{ ingest_get_extra_fields_logs.counts_by_model }}"
#              "log_group_name": "{{ ingest_get_extra_fields_logs.log_group_name }}"
#            }
#          },
#          "description": "Push errors to Slack channel",
#        }

#      ]
  })
}
