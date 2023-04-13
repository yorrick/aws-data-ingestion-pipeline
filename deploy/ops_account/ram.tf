resource "aws_ram_resource_share" "incident_manager_resource_share" {
  name                      = "incident_manager_resource_share"
  allow_external_principals = true
}

resource "aws_ram_principal_association" "incident_manager_products_prod_association" {
  principal          = local.master_account_products_prod_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_principal_association" "incident_manager_products_dev_association" {
  principal          = local.master_account_products_dev_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_resource_association" "incident_manager_escalation_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = local.incident_manager_escalation_plan_arn
}





resource "aws_ram_resource_association" "response_plans" {
  for_each = toset([
    local.dev_data_loss_response_plan_arn,
    local.prod_data_loss_response_plan_arn,
    local.dev_service_degradation_response_plan_arn,
    local.prod_service_degradation_response_plan_arn,
    local.dev_data_not_ready_for_processing_response_plan_arn,
    local.prod_data_not_ready_for_processing_response_plan_arn,
    local.dev_data_processing_failed_response_plan_arn,
    local.prod_data_processing_failed_response_plan_arn,
    local.prod_data_processing_dbt_query_execution_time_anomaly_response_plan_arn,
  ])

  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = each.value
}
