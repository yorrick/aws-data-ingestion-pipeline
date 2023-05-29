module "guardduty_setup_main_region" {
  source               = "../modules/guardduty-setup"
  ip_set_name          = "phoenix_ipset"
  ip_set_location      = "s3://${aws_s3_object.phoenix_ipset.bucket}/${aws_s3_object.phoenix_ipset.key}"
  providers = {
    aws = aws.main
  }
}

module "guardduty_setup_backup_region" {
  source               = "../modules/guardduty-setup"
  ip_set_name          = "phoenix_ipset"
  ip_set_location      = "s3://${aws_s3_object.phoenix_ipset.bucket}/${aws_s3_object.phoenix_ipset.key}"
  providers = {
    aws = aws.backup
  }
}

module "guardduty_setup_ca-central-1_region" {
  source               = "../modules/guardduty-setup"
  ip_set_name          = "phoenix_ipset"
  ip_set_location      = "s3://${aws_s3_object.phoenix_ipset.bucket}/${aws_s3_object.phoenix_ipset.key}"
  providers = {
    aws = aws.ca-central-1
  }
}

locals {
  phoenix_ipset_s3_path = "guardduty/ipsets/phoenix.txt"
}

resource "aws_s3_object" "phoenix_ipset" {
  content = join("\n", concat(
      values(var.phx_vpn_cidrs),
      [for ip in var.extra_whitelisted_ips : "${split("#", ip)[1]}/32"]
    ))
  bucket  = module.us-east-1_telemetry_artifacts.bucket_name
  key     = local.phoenix_ipset_s3_path
}
