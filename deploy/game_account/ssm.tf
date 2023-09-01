# All parameters under "/account/terraform_variables/" are given to terraform
# as variables during apply
resource "aws_ssm_parameter" "ingest_api_dns_switch_info" {
  count = length(var.ingest_api_dns_switch_info) == 0 ? 0 : 1
  name  = "/account/terraform_variables/ingest_api_dns_switch_info"
  type  = "String"
  value = var.ingest_api_dns_switch_info
}


resource "aws_ssm_parameter" "validate_ingest_api_dns_switch_certificate" {
  name  = "/account/terraform_variables/validate_ingest_api_dns_switch_certificate"
  type  = "String"
  value = var.validate_ingest_api_dns_switch_certificate
}

module "concurrent_lambda_executions_quota" {
  source = "../modules/export"
  names = [
    "/account/terraform_variables/concurrent_lambda_executions_quota",
  ]

  value = var.concurrent_lambda_executions_quota
}

module "telemetry_api_client_key" {
  count = var.telemetry_api_client_key == "" ? 0 : 1
  source = "../modules/export"
  names  = ["/account/terraform_variables/telemetry_api_client_key"]
  value = var.telemetry_api_client_key
}

module "adhoc_vpcs" {
  count = length(var.adhoc_vpcs) > 0 ? 1 : 0
  source = "../modules/export"
  names = [
    "/account/terraform_variables/adhoc_vpcs",
  ]

  type  = "StringList"
  value = join(",", var.adhoc_vpcs)
}

module "response_plan_type" {
  source = "../modules/export"
  names = [
    "/account/terraform_variables/response_plan_type",
  ]

  value = var.response_plan_type
}

module "waf_blocked_requests_anomaly_detection_band_width" {
  source = "../modules/export"
  names = [
    "/account/terraform_variables/waf_blocked_requests_anomaly_detection_band_width",
  ]

  value = var.waf_blocked_requests_anomaly_detection_band_width
}
