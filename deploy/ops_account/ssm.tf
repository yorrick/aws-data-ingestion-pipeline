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
