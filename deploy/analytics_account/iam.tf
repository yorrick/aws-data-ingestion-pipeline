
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
                "Resource": "${module.gs_export_bucket.bucket_arn}/*"
            }
        ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "gs_connector_put" {
  role       = aws_iam_role.gs_connector.name
  policy_arn = aws_iam_policy.gs_connector_put.arn
}


# Braze export integration:
# note that Dashboard Data Export will require different permissions if we ever set that up:
# see: https://www.braze.com/docs/partners/data_and_infrastructure_agility/cloud_storage/amazon_s3/#dashboard-data-export
resource "aws_iam_role" "braze_connector" {
  name = "braze_connector"
  path = "/"

  assume_role_policy = jsonencode(

    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": "sts:AssumeRole",
                "Principal": {
                    "AWS": "arn:aws:iam::716373062512:root"
                },
                "Condition": {
                    "StringEquals": {
                        "sts:ExternalId": "9dc842c7-9a6e-4977-8150-8ddde3cecc3e"
                    }
                }
            }
        ]
    }

  )

  tags = {}
}


resource "aws_iam_policy" "braze_connector_policy" {
  name        = "braze_connector_policy"
  path        = "/"
  policy      = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": ["s3:ListBucket", "s3:GetBucketLocation"],
                "Resource": [module.braze_currents_export_bucket.bucket_arn]
            },
            {
                "Effect": "Allow",
                "Action": ["s3:PutObject", "s3:GetObject"],
                "Resource": ["${module.braze_currents_export_bucket.bucket_arn}/*"]
            }
        ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "braze_connector_policy" {
  role       = aws_iam_role.braze_connector.name
  policy_arn = aws_iam_policy.braze_connector_policy.arn
}


# hex integration user:
resource "aws_iam_user" "hex_user" {
  name = "HexUser"
}

resource "aws_iam_user_policy" "hex_user_policy" {

  name        = "AthenaQueryPolicy"
  user        = aws_iam_user.hex_user.name

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [

      {
        Effect = "Allow",
        Action = [
          "s3:PutObject",
          "s3:ListMultipartUploadParts",
          "s3:ListBucketMultipartUploads",
          "s3:ListBucket",
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:GetBucketLocation",
          "s3:AbortMultipartUpload"
        ],
        Resource = [
          "*"
        ]
      },

      {
        Effect = "Allow",
        Action = [
          "glue:*"
        ],
        Resource = [
          "*"
        ]
      },

      {
        Effect = "Allow",
        Action = [
          "kms:*"
        ],
        Resource = [
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1",
          "arn:aws:s3:::aws-athena-query-results-analytics-us-east-1/*",
          "arn:aws:s3:::gsheets-sync-analytics-us-east-1",
          "arn:aws:s3:::gsheets-sync-analytics-us-east-1/*"
        ]
      }
    ]
  })
}

resource "aws_iam_policy_attachment" "hex_user_athena_attachment" {
  name       = "hexUser-AmazonAthenaFullAccess"
  policy_arn = "arn:aws:iam::aws:policy/AmazonAthenaFullAccess"
  users      = [aws_iam_user.hex_user.name]
}