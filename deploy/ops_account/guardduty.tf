module "guardduty_setup_main_region" {
  source               = "../modules/guardduty-setup"
  providers = {
    aws = aws.main
  }
}

module "guardduty_setup_backup_region" {
  source               = "../modules/guardduty-setup"
  providers = {
    aws = aws.backup
  }
}

module "guardduty_setup_ca-central-1_region" {
  source               = "../modules/guardduty-setup"
  providers = {
    aws = aws.ca-central-1
  }
}

# TODO add trusted IP list

