resource "aws_ram_resource_share" "incident_manager_resource_share" {
  name                      = "incident_manager_resource_share"
  allow_external_principals = true
}

resource "aws_ram_principal_association" "incident_manager_liveops_facing_products_association" {
  principal          = local.liveops_facing_products_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_principal_association" "incident_manager_client_facing_products_association" {
  principal          = local.client_facing_products_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_principal_association" "incident_manager_phoenix_facing_products_association" {
  principal          = local.phoenix_facing_products_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_resource_association" "incident_manager_escalation_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = local.default_escalation_plan
}





resource "aws_ram_resource_association" "data_loss_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.data_loss_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "service_degradation_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.service_degradation_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "data_not_ready_for_processing_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.data_not_ready_for_processing_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "data_processing_failed_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.data_processing_failed_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "prod_data_processing_failed_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.data_processing_failed_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "data_processing_dbt_query_execution_issue_response_plan" {
  for_each = toset(["phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.data_processing_dbt_query_execution_issue_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "external_integration_failure_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.external_integration_failure_response_plan[each.value].arn
}

resource "aws_ram_resource_association" "liveops_integrations_failure_response_plan" {
  for_each = toset(["internal", "phoenix_facing", "client_facing"])
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.liveops_integrations_failure_response_plan[each.value].arn
}
