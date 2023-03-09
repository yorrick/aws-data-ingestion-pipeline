resource "aws_accessanalyzer_analyzer" "account" {
  analyzer_name = "account-analyzer"
}

resource "aws_accessanalyzer_analyzer" "organization" {
  depends_on = [aws_organizations_organization.phoenix]

  analyzer_name = "organization-analyzer"
  type          = "ORGANIZATION"
}
