
# enables Macie
resource "aws_macie2_account" "account" {
  finding_publishing_frequency = "FIFTEEN_MINUTES"
  status                       = "ENABLED"
}

resource "aws_macie2_organization_admin_account" "ops_account_main_region" {
  admin_account_id = local.ops_account_id
  depends_on       = [aws_macie2_account.account]
  provider = aws.main
}

resource "aws_macie2_organization_admin_account" "ops_account_us-west-2_region" {
  admin_account_id = local.ops_account_id
  depends_on       = [aws_macie2_account.account]
  provider = aws.us-west-2
}

resource "aws_macie2_organization_admin_account" "ops_account_ca-central-1_region" {
  admin_account_id = local.ops_account_id
  depends_on       = [aws_macie2_account.account]
  provider = aws.ca-central-1
}
