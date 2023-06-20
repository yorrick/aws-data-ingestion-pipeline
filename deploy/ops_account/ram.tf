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
  resource_arn       = local.incident_manager_escalation_plan_arn
}





resource "aws_ram_resource_association" "dev_data_loss_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.dev_data_loss_response_plan.arn
}

resource "aws_ram_resource_association" "prod_data_loss_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_data_loss_response_plan.arn
}

resource "aws_ram_resource_association" "dev_service_degradation_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.dev_service_degradation_response_plan.arn
}

resource "aws_ram_resource_association" "dev_data_not_ready_for_processing_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.dev_data_not_ready_for_processing_response_plan.arn
}

resource "aws_ram_resource_association" "dev_data_processing_failed_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.dev_data_processing_failed_response_plan.arn
}

resource "aws_ram_resource_association" "prod_data_processing_failed_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_data_processing_failed_response_plan.arn
}

resource "aws_ram_resource_association" "prod_data_processing_dbt_query_execution_time_anomaly_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_data_processing_dbt_query_execution_time_anomaly_response_plan.arn
}

resource "aws_ram_resource_association" "prod_data_not_ready_for_processing_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_data_not_ready_for_processing_response_plan.arn
}

resource "aws_ram_resource_association" "prod_service_degradation_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_service_degradation_response_plan.arn
}


resource "aws_ram_resource_association" "dev_external_integration_failure_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.dev_external_integration_failure_response_plan.arn
}

resource "aws_ram_resource_association" "prod_external_integration_failure_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = awscc_ssmincidents_response_plan.prod_external_integration_failure_response_plan.arn
}
