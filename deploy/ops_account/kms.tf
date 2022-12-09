resource "aws_kms_alias" "cloudwatch_log_group" {
  target_key_id = aws_kms_key.cloudwatch_log_group.id
  name = "alias/cloudwatch-log-group"
}

resource "aws_kms_key" "cloudwatch_log_group" {
  description             = "CloudWatch Log Group key"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Id" : "key-default-1",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Principal" : {
            "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          },
          "Action" : "kms:*",
          "Resource" : "*"
        },
        {
          "Effect": "Allow",
          "Principal": { "Service": "logs.${var.terraform_backend_region}.amazonaws.com" },
          "Action": [
            "kms:Encrypt*",
            "kms:Decrypt*",
            "kms:ReEncrypt*",
            "kms:GenerateDataKey*",
            "kms:Describe*"
          ],
          "Resource": "*"
        }
      ]
    }
)
}