module "vpc_flow_log" {
  source = "../modules/vpc-flow-log"

  vpc_id = var.default_vpc_id
  resource_prefix = terraform.workspace
}
