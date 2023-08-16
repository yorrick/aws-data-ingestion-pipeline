resource "aws_ssm_parameter" "extra_whitelisted_ips" {
  count = length(var.extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/account/terraform_variables/extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.extra_whitelisted_ips)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "awscc_ssmincidents_response_plan" "config_compliance_failure_response_plan" {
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
    chatbot_sns = [module.security_notifications.topic_arn]
  }

  engagements = [local.default_escalation_plan]

}


resource "awscc_ssmincidents_response_plan" "prod_data_processing_dbt_query_execution_time_anomaly_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-data-processing-dbt-query-execution-time-anomaly-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_dbt_query_execution_time_anomaly_response_plan.md.tmpl", {
    })
  }

  display_name = "Prod data processing dbt query execution time anomaly"
  name = "prod-data-processing-dbt-query-execution-time-anomaly-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "prod_data_not_ready_for_processing_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-data-not-ready-for-processing-response-plan"
    summary = templatefile("${path.module}/response_plans/data_not_ready_for_processing_response_plan.md.tmpl", {
    })
  }

  display_name = "Prod data not ready for processing"
  name = "prod-data-not-ready-for-processing-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "dev_data_not_ready_for_processing_response_plan" {
  incident_template = {
    impact = 4
    title = "dev-data-not-ready-for-processing-response-plan"
    summary = templatefile("${path.module}/response_plans/data_not_ready_for_processing_response_plan.md.tmpl", {
    })
  }

  display_name = "Dev data not ready for processing"
  name = "dev-data-not-ready-for-processing-response-plan"

  chat_channel = {
    chatbot_sns = [module.dev_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "prod_service_degradation_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-service-degradation-response-plan"
    summary = templatefile("${path.module}/response_plans/service_degradation_response_plan.md.tmpl", {
    })
  }

  display_name = "Prod service degradation"
  name = "prod-service-degradation-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "dev_service_degradation_response_plan" {
  incident_template = {
    impact = 4
    title = "dev-service-degradation-response-plan"
    summary = templatefile("${path.module}/response_plans/service_degradation_response_plan.md.tmpl", {
    })
  }

  display_name = "Dev service degradation"
  name = "dev-service-degradation-response-plan"

  chat_channel = {
    chatbot_sns = [module.dev_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "prod_data_loss_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-data-loss-response-plan"
    summary = templatefile("${path.module}/response_plans/data_loss_response_plan.md.tmpl", {
      athena_schema = aws_athena_database.wafrulesdb.name
      athena_table = aws_glue_catalog_table.wafrules.name
    })
  }

  display_name = "Prod data loss"
  name = "prod-data-loss-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "dev_data_loss_response_plan" {
  incident_template = {
    impact = 4
    title = "dev-data-loss-response-plan"
    summary = templatefile("${path.module}/response_plans/data_loss_response_plan.md.tmpl", {
      athena_schema = aws_athena_database.wafrulesdb.name
      athena_table = aws_glue_catalog_table.wafrules.name
    })
  }

  display_name = "Dev data loss"
  name = "dev-data-loss-response-plan"

  chat_channel = {
    chatbot_sns = [module.dev_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "prod_data_processing_failed_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-data-processing-failed-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_failed_response_plan.md.tmpl", {
    })
  }

  display_name = "Prod data processing failed"
  name = "prod-data-processing-failed-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "dev_data_processing_failed_response_plan" {
  incident_template = {
    impact = 4
    title = "dev-data-processing-failed-response-plan"
    summary = templatefile("${path.module}/response_plans/data_processing_failed_response_plan.md.tmpl", {
    })
  }

  display_name = "Dev data processing failed"
  name = "dev-data-processing-failed-response-plan"

  chat_channel = {
    chatbot_sns = [module.dev_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}


resource "awscc_ssmincidents_response_plan" "dev_external_integration_failure_response_plan" {
  incident_template = {
    impact = 4
    title = "dev-external-integration-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/external-integration-failure-response-plan.md.tmpl", {
    })
  }

  display_name = "Dev external integration failure"
  name = "dev-external-integration-failure-response-plan"

  chat_channel = {
    chatbot_sns = [module.dev_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

resource "awscc_ssmincidents_response_plan" "prod_external_integration_failure_response_plan" {
  incident_template = {
    impact = 4
    title = "prod-external-integration-failure-response-plan"
    summary = templatefile("${path.module}/response_plans/external-integration-failure-response-plan.md.tmpl", {
    })
  }

  display_name = "Prod external integration failure"
  name = "prod-external-integration-failure-response-plan"

  chat_channel = {
    chatbot_sns = [module.prod_incident_topic.topic_arn]
  }

  engagements = [local.default_escalation_plan]
}

