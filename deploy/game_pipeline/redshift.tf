resource "aws_iam_role" "redshift_serverless" {
  count = var.create_redshift_resources ? 1 : 0
  name = "${terraform.workspace}-redshift_serverless"

  assume_role_policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Effect": "Allow",
              "Principal": {
                  "Service": [
                      "sagemaker.amazonaws.com",
                      "redshift.amazonaws.com",
                      "redshift-serverless.amazonaws.com"
                  ]
              },
              "Action": "sts:AssumeRole"
          }
      ]
    }
  )

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AmazonRedshiftAllCommandsFullAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AmazonRedshiftAllCommandsFullAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AmazonS3ReadOnlyAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AWSGlueConsoleFullAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AWSGlueConsoleFullAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_s3_access" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = aws_iam_policy.redshift_serverless_s3[count.index].arn
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_policy" "redshift_serverless_s3" {
  count = var.create_redshift_resources ? 1 : 0
  name = "${terraform.workspace}-redshift_serverless_s3"

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Action": [
                  "s3:GetObject",
                  "s3:GetBucketAcl",
                  "s3:GetBucketCors",
                  "s3:GetEncryptionConfiguration",
                  "s3:GetBucketLocation",
                  "s3:ListBucket",
                  "s3:ListAllMyBuckets",
                  "s3:ListMultipartUploadParts",
                  "s3:ListBucketMultipartUploads",
                  "s3:PutObject",
                  "s3:PutBucketAcl",
                  "s3:PutBucketCors",
                  "s3:DeleteObject",
                  "s3:AbortMultipartUpload",
                  "s3:CreateBucket"
              ],
              "Effect": "Allow",
              "Resource": [
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}/*",
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}"
              ]
          }
      ]
    }
  )

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_security_group" "redshift_serverless" {
  count = var.create_redshift_resources ? 1 : 0
  name        = "${terraform.workspace}-redshift_serverless"
  description = "Redshift Serverless SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow traffic on port 5439 for Redshift from anywhere"
    from_port   = 5439
    to_port     = 5439
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # only adds the rule if Airflow resources are created
  dynamic "ingress" {
    for_each = range(0, var.create_airflow_resources ? 1 : 0)
    content {
      description = "Allow traffic on port 5439 for Redshift from Airflow"
      from_port   = 5439
      to_port     = 5439
      protocol    = "tcp"
      security_groups = [aws_security_group.telemetry_airflow[0].id]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}
