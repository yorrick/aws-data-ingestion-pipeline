resource "aws_ram_resource_share" "incident_manager_resource_share" {
  name                      = "incident_manager_resource_share"
  allow_external_principals = true
}

resource "aws_ram_resource_association" "incident_manager_escalation_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = var.incident_manager_escalation_plan_arn
}

resource "aws_ram_resource_association" "incident_manager_data-loss_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = var.incident_manager_data-loss_response_plan_arn
}

resource "aws_ram_resource_association" "incident_manager_dev-integration-broken_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
  resource_arn       = var.incident_manager_dev-integration-broken_response_plan_arn
}

resource "aws_ram_principal_association" "incident_manager_products_prod_association" {
  principal          = var.master_account_products_prod_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}

resource "aws_ram_principal_association" "incident_manager_products_dev_association" {
  principal          = var.master_account_products_dev_ou_arn
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
}
