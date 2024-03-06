# GCP connector stuff.
# creates a role for GCP to use to query athena, access glue, and access S3 data.
# S3 data is generally the telemetry bucket.
# https://jpassing.com/2021/10/05/authenticating-to-aws-by-using-a-google-cloud-service-account-and-assumerolewithwebidentity/
# https://aws.amazon.com/blogs/security/access-aws-using-a-google-cloud-platform-native-workload-identity/
# https://cloud.google.com/compute/docs/instances/verifying-instance-identity
resource "aws_iam_policy" "gcp_athena_connector_athena_access" {
  name        = "gcp_athena_connector_athena_access"
  path        = "/"
  policy      = jsonencode({
    Version   = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = [
          "athena:*"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = [
          "glue:UpdateUserDefinedFunction",
          "glue:UpdateTable",
          "glue:UpdatePartition",
          "glue:UpdateDatabase",
          "glue:GetUserDefinedFunctions",
          "glue:GetUserDefinedFunction",
          "glue:GetTables",
          "glue:GetTable",
          "glue:GetPartitions",
          "glue:GetPartition",
          "glue:GetDatabases",
          "glue:GetDatabase",
          "glue:DeleteUserDefinedFunction",
          "glue:DeleteTable",
          "glue:DeletePartition",
          "glue:DeleteDatabase",
          "glue:CreateUserDefinedFunction",
          "glue:CreateTable",
          "glue:CreatePartition",
          "glue:CreateDatabase",
          "glue:TagResource",
          "glue:BatchGetPartition",
          "glue:BatchDeleteTable",
          "glue:BatchDeletePartition",
          "glue:BatchCreatePartition",
        ]
        Resource = "*"
      },
    ]
  })

}

resource "aws_iam_policy" "gcp_athena_connector_s3_access" {
  name = "gcp_athena_connector_s3_access"
  path = "/"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:ListMultipartUploadParts",
          "s3:ListBucketMultipartUploads",
          "s3:ListBucket",
          "s3:GetObject",
          "s3:GetBucketLocation",
          "s3:CreateBucket",
          "s3:AbortMultipartUpload",
        ]
        Resource = [
          var.read_s3_bucket_arn,
          "${var.read_s3_bucket_arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = "kms:*"
        Resource = [
          var.read_s3_bucket_arn,
          "${var.read_s3_bucket_arn}/*"
        ]
      },
    ]
  })

}

resource "aws_iam_role" "gcp_athena_connector" {

  # todo: something here will probably need the "access-pii" resource tag for prod to work.

  name = "gcp_athena_connector"
  path = "/"

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = {
        Federated = "accounts.google.com"
      }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "accounts.google.com:aud" = var.google_aud
        }
      }
    },

      #todo: remove hard-coded local aud.
    {
      Effect    = "Allow"
      Principal = {
        Federated = "accounts.google.com"
      }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "accounts.google.com:aud" = "32555940559.apps.googleusercontent.com"
        }
      }

    }]
  })

}

resource "aws_iam_role_policy_attachment" "gcp_athena_connector_athena_access" {
  role       = aws_iam_role.gcp_athena_connector.name
  policy_arn = aws_iam_policy.gcp_athena_connector_athena_access.arn
}

resource "aws_iam_role_policy_attachment" "gcp_athena_connector_s3_access" {
  role       = aws_iam_role.gcp_athena_connector.name
  policy_arn = aws_iam_policy.gcp_athena_connector_s3_access.arn
}

