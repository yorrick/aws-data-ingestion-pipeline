resource "aws_iam_policy" "athena" {
  name   = var.athena_policy_name
  path   = "/"
  policy = data.aws_iam_policy_document.athena.json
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
      "glue:BatchCreatePartition",
      "glue:BatchDeletePartition",
      "glue:BatchGetPartition",
      "glue:CreateDatabase",
      "glue:TagResource",
      "glue:CreateTable",
      "glue:CreateUserDefinedFunction",
      "glue:DeleteDatabase",
      "glue:DeletePartition",
      "glue:DeleteTable",
      "glue:DeleteUserDefinedFunction",
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:GetPartition",
      "glue:GetPartitions",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetUserDefinedFunction",
      "glue:GetUserDefinedFunctions",
      "glue:UpdateDatabase",
      "glue:UpdatePartition",
      "glue:UpdateTable",
      "glue:UpdateUserDefinedFunction",
      "glue:BatchDeleteTable",
      "glue:CreatePartition",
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
      "s3:PutObject"
    ]
    effect   = "Allow"
    resources = [
      "arn:aws:s3:::${var.cost_and_usage_reports_bucket}",
      "arn:aws:s3:::${var.cost_and_usage_reports_bucket}/*",
    ]
  }
}

resource "aws_iam_policy" "sqlworkbench" {
  name   = var.sqlworkbench_policy_name
  path   = "/"
  policy = data.aws_iam_policy_document.sqlworkbench.json
}

data "aws_iam_policy_document" "sqlworkbench" {
  statement {
    actions = [
      "sqlworkbench:*"
    ]
    effect    = "Allow"
    resources = ["*"]
  }
}
