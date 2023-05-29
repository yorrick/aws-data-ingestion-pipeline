# A detector is automatically created when delegated admin is enabled in organizations
data "aws_guardduty_detector" "detector" {
  provider = aws
}

resource "aws_guardduty_organization_configuration" "config" {
  auto_enable_organization_members = "ALL"
  detector_id = data.aws_guardduty_detector.detector.id
  provider = aws
}

resource "aws_guardduty_ipset" "ipset" {
  activate    = true
  detector_id = data.aws_guardduty_detector.detector.id
  format      = "TXT"
  location    = var.ip_set_location
  name        = var.ip_set_name
  
  provider = aws
}
