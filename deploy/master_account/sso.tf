data "aws_ssoadmin_instances" "aws_phoenix" {}

resource "aws_ssoadmin_permission_set" "sql_client" {
  name             = "SQLClient"
  description      = "Permission for SQL client to use Athena"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT12H"
}

resource "aws_ssoadmin_managed_policy_attachment" "sql_client_redshift" {
  instance_arn       = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  managed_policy_arn = "arn:aws:iam::aws:policy/AmazonRedshiftFullAccess"
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn
}

data "aws_iam_policy_document" "athena" {
  statement {
    actions = [
      "athena:*"
    ]
    effect    = "Allow"
    resources = ["*"]
  }
  
  statement {
    actions = [
      "glue:CreateDatabase",
      "glue:DeleteDatabase",
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:UpdateDatabase",
      "glue:CreateTable",
      "glue:DeleteTable",
      "glue:BatchDeleteTable",
      "glue:UpdateTable",
      "glue:GetTable",
      "glue:GetTables",
      "glue:BatchCreatePartition",
      "glue:CreatePartition",
      "glue:DeletePartition",
      "glue:BatchDeletePartition",
      "glue:UpdatePartition",
      "glue:GetPartition",
      "glue:GetPartitions",
      "glue:BatchGetPartition",
    ]
    effect   = "Allow"
    resources = ["*"]
  }

  statement {
    actions = [
      "s3:GetBucketLocation",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
      "s3:ListMultipartUploadParts",
      "s3:AbortMultipartUpload",
      "s3:CreateBucket",
      "s3:PutObject",
    ]
    effect   = "Allow"
    resources = [
      "arn:aws:s3:::*",
      "arn:aws:s3:::*/*",
    ]
  }

  statement {
    actions = [
      "s3:GetBucketLocation",
      "s3:GetObject",
      "s3:ListBucket",
    ]
    effect   = "Allow"
    resources = [
      "arn:aws:s3:::*",
      "arn:aws:s3:::*/*",
    ]
  }
}

resource "aws_ssoadmin_permission_set_inline_policy" "sql_client_athena" {
  inline_policy = data.aws_iam_policy_document.athena.json
  instance_arn  = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  permission_set_arn = aws_ssoadmin_permission_set.sql_client.arn
}




resource "aws_ssoadmin_permission_set" "aws_power_user_access" {
  name             = "AWSPowerUserAccess"
  description      = "Provides full access to AWS services and resources, but does not allow management of Users and groups"
  instance_arn     = tolist(data.aws_ssoadmin_instances.aws_phoenix.arns)[0]
  session_duration = "PT8H"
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
  session_duration = "PT4H"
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
