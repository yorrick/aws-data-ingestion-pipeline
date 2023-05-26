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



#resource "aws_guardduty_detector" "detector" {
#  enable = true
#  provider = aws.main
#}
#
## Manages the GuardDuty Organization Configuration in the current AWS Region
#resource "aws_guardduty_organization_configuration" "config" {
#  auto_enable_organization_members = "ALL"
#  detector_id = aws_guardduty_detector.detector.id
#  provider = aws.main
#}


#resource "aws_guardduty_detector" "detector_backup_region" {
#  enable = true
#  provider = aws.backup
#}
#
## Manages the GuardDuty Organization Configuration in the current AWS Region
#resource "aws_guardduty_organization_configuration" "config_backup_region" {
#  auto_enable_organization_members = "ALL"
#  detector_id = aws_guardduty_detector.detector_backup_region.id
#  provider = aws.backup
#}
#
#resource "aws_guardduty_detector" "detector_ca-central-1_region" {
#  enable = true
#  provider = aws.ca-central-1
#}

# TODO add trusted IP list