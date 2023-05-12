data "aws_ssoadmin_instances" "aws_phoenix" {}




resource "aws_ssoadmin_permission_set" "sql_client" {
  name             = "SQLClient"
  description      = "Permission for SQL client to use Athena"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT12H"
}

resource "aws_ssoadmin_customer_managed_policy_attachment" "sql_client_athena" {
  instance_arn  = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn

  customer_managed_policy_reference {
    # If your permission set will be provisioned in multiple AWS accounts, a policy with the same name must exist in each account.
    name = var.athena_policy_name
  }
}

resource "aws_ssoadmin_customer_managed_policy_attachment" "sql_client_sqlworkbench" {
  instance_arn  = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn

  customer_managed_policy_reference {
    name = var.sqlworkbench_policy_name
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "sql_client_AmazonRedshiftAllCommandsFullAccess" {
  managed_policy_arn = "arn:aws:iam::aws:policy/AmazonRedshiftAllCommandsFullAccess"
  instance_arn  = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn
}

resource "aws_ssoadmin_managed_policy_attachment" "sql_client_AmazonRedshiftFullAccess" {
  managed_policy_arn = "arn:aws:iam::aws:policy/AmazonRedshiftFullAccess"
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn
}






resource "aws_ssoadmin_permission_set" "aws_power_user_access" {
  name             = "AWSPowerUserAccess"
  description      = "Provides full access to AWS services and resources, but does not allow management of Users and groups"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT12H"
}

resource "aws_ssoadmin_managed_policy_attachment" "aws_power_user_access" {
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
  permission_set_arn = aws_ssoadmin_permission_set.aws_power_user_access.arn
}



resource "aws_ssoadmin_permission_set" "aws_administrator_access" {
  name             = "AWSAdministratorAccess"
  description      = "Provides full access to AWS services and resources"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT12H"
}

resource "aws_ssoadmin_managed_policy_attachment" "aws_administrator_access" {
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
  permission_set_arn = aws_ssoadmin_permission_set.aws_administrator_access.arn
}



resource "aws_ssoadmin_permission_set" "aws_read_only_access" {
  name             = "AWSReadOnlyAccess"
  description      = "This policy grants permissions to view resources and basic metadata across all AWS services"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT1H"
}

resource "aws_ssoadmin_managed_policy_attachment" "aws_read_only_access" {
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  managed_policy_arn = "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"
  permission_set_arn = aws_ssoadmin_permission_set.aws_read_only_access.arn
}


resource "aws_ssoadmin_permission_set" "billing" {
  name             = "Billing"
  description      = "Full access to Billing"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT1H"
}

resource "aws_ssoadmin_managed_policy_attachment" "billing" {
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  managed_policy_arn = "arn:aws:iam::aws:policy/job-function/Billing"
  permission_set_arn = aws_ssoadmin_permission_set.billing.arn
}
