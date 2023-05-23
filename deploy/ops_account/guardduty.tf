resource "aws_guardduty_detector" "detector" {
  enable = true
}

resource "aws_guardduty_organization_configuration" "config" {
  auto_enable = true
  detector_id = aws_guardduty_detector.detector.id
}
