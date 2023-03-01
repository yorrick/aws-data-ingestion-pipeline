resource "aws_kms_alias" "secrets_manager" {
  target_key_id = aws_kms_key.secrets_manager.id
  name = "alias/secrets-manager-${terraform.workspace}"
}

resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }

  policy = jsonencode(
{
  "Version" : "2012-10-17",
  "Statement" : [ {
      "Effect" : "Allow",
      "Principal" : {
        "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      },
      "Action" : "kms:*",
      "Resource" : "*"
    },
    {
      "Effect": "Allow",
      "Principal": { "Service": "secretsmanager.${var.terraform_backend_region}.amazonaws.com" },
      "Action": [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "*"
      },
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.terraform_backend_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN" : "arn:aws:secretsmanager:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:secret:${local.product_accounts_secret_name}-??????"
        },
        "ForAnyValue:StringLike":{
          "aws:PrincipalOrgPaths":[local.operationOUPath]
        }
      }
    }
  ]
}
)
}
