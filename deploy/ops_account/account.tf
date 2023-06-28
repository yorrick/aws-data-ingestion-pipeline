resource "aws_account_alternate_contact" "operations" {
  alternate_contact_type = "OPERATIONS"

  name          = "Hydra Insights Ops Team"
  title         = "Hydra insights ops team"
  email_address = "hydra-insights-ops@phxlabs.ca"
  phone_number  = "604-774-5013"
}

resource "aws_account_alternate_contact" "security" {
  alternate_contact_type = "SECURITY"

  name          = "Hydra Insights Ops Team"
  title         = "Hydra insights ops team"
  email_address = "hydra-insights-ops@phxlabs.ca"
  phone_number  = "604-774-5013"
}

resource "aws_account_alternate_contact" "billing" {
  alternate_contact_type = "BILLING"

  name          = "Todd Derechey"
  title         = "Director of Finance"
  email_address = "tderechey@phxlabs.ca"
  phone_number  = "604-757-2858"
}

