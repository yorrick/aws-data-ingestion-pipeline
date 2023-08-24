resource "aws_ssm_parameter" "extra_whitelisted_ips" {
  count = length(var.extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/account/terraform_variables/extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.extra_whitelisted_ips)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "awscc_ssmincidents_response_plan" "organization_config_compliance_failure_response_plan" {
  incident_template = {
    impact = 4
    title = "config-compliance-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/config_compliance_failure_response_plan.md.tmpl", {
      region = data.aws_region.main.name
      aggregator_name = aws_config_configuration_aggregator.organization.name
    })
    # By default, Incident Manager automatically deduplicates multiple incidents created by the same Amazon CloudWatch alarm or Amazon EventBridge event. You don't have to enter your own deduplication string to prevent duplication for these resource types.
    # https://docs.aws.amazon.com/incident-manager/latest/userguide/response-plans.html
    # dedupe_string = "config-compliance-failure-response-plan"
  }

  display_name = "Config compliance failure"
  name = "config-compliance-failure-response-plan"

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

resource "awscc_ssmincidents_response_plan" "data_processing_dbt_query_execution_time_anomaly_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])

  incident_template = {
    impact = 4
    title = "${each.value}-data-processing-dbt-query-execution-time-anomaly-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_dbt_query_execution_time_anomaly_response_plan.md.tmpl", {
    })
  }

  display_name = "${each.value} data processing dbt query execution time anomaly"
  name = "${each.value}-data-processing-dbt-query-execution-time-anomaly-response-plan"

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
