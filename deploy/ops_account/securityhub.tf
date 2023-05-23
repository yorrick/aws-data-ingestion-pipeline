resource "aws_securityhub_organization_configuration" "config" {
  auto_enable = true
  # Enables AWS Foundational Security Best Practices v1.0.0
  # and CIS AWS Foundations Benchmark v1.2.0
  auto_enable_standards = "DEFAULT"
}

resource "aws_securityhub_finding_aggregator" "aggregator" {
  linking_mode = "ALL_REGIONS"
}
