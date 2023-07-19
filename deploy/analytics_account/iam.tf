
#GCP connection things:
resource "aws_iam_policy" "gcp_athena_connector_athena_access" {
  name        = "gcp_athena_connector_athena_access"
  path        = "/"
  policy      = jsonencode({
    Version   = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = [
          "athena:Get*",
          "athena:List*",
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
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1",
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1/*",
        ]
      },
      {
        Effect = "Allow"
        Action = "kms:*"
        Resource = [
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1",
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1/*",
        ]
      },
    ]
  })
}

resource "aws_iam_role" "gcp_athena_connector" {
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
          "accounts.google.com:aud" = "101209742118921089694"
        }
      }
    }]
  })

  managed_policy_arns = [
    "arn:aws:iam::699244842232:policy/gcp_athena_connector_athena_access",
    "arn:aws:iam::699244842232:policy/gcp_athena_connector_s3_access",
  ]

  tags = {}
}

resource "aws_iam_role_policy_attachment" "gcp_athena_connector_athena_access" {
  role       = aws_iam_role.gcp_athena_connector.name
  policy_arn = "arn:aws:iam::699244842232:policy/gcp_athena_connector_athena_access"
}

resource "aws_iam_role_policy_attachment" "gcp_athena_connector_s3_access" {
  role       = aws_iam_role.gcp_athena_connector.name
  policy_arn = "arn:aws:iam::699244842232:policy/gcp_athena_connector_s3_access"
}

# gamesight integration:
resource "aws_iam_role" "gs_connector" {
  name = "gamesight_connector"
  path = "/"

  assume_role_policy = jsonencode(

    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "arn:aws:iam::796380527832:role/GamesightS3ExportProd"
          },
          "Action": "sts:AssumeRole"
        }
      ]
    }

  )

  managed_policy_arns = [
    "arn:aws:iam::699244842232:policy/gcp_athena_connector_athena_access",
    "arn:aws:iam::699244842232:policy/gcp_athena_connector_s3_access",
  ]

  tags = {}
}

resource "aws_iam_policy" "gs_connector_put" {
  name        = "gamesight_connector_put"
  path        = "/"
  policy      = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": [
                    "s3:PutObject"
                ],
                "Resource": aws_s3_bucket.gs_export_bucket.arn
            }
        ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "gs_connector_put" {
  role       = aws_iam_role.gs_connector.name
  policy_arn = aws_iam_policy.gs_connector_put.arn
}
