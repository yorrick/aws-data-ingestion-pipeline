
module "adhoc_vpcs_flow_log" {
  for_each = {for vpc in var.adhoc_vpcs : split("#", vpc)[0] => split("#", vpc)[1]}
  source = "../modules/vpc-flow-log"

  vpc_id = each.value
  resource_prefix = each.key

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}
