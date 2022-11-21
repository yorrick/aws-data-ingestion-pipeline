module "terraform_info_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/TERRAFORM_INFO"
  kms_key_id = aws_kms_alias.secrets_manager.arn
  ops_role_arn = var.ops_role_arn
  tags = {
    tf_workspace = terraform.workspace
  }
}


#locals {
#  terraform_info_secret_name = "/environment/${var.environment_name}/TERRAFORM_INFO"
#}
#
#resource "aws_secretsmanager_secret" "terraform_info" {
#  name = local.terraform_info_secret_name
#  kms_key_id = aws_kms_alias.secrets_manager.arn
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}
#
## maybe this should just be done through python scripts and not through TF
#resource "aws_secretsmanager_secret_version" "terraform_info" {
#  secret_id     = aws_secretsmanager_secret.terraform_info.id
#  # this is managed dynamically by provisioning scripts
#  secret_string = jsonencode([])
#  lifecycle {
#    ignore_changes = [secret_string]
#  }
#}
#
#resource "aws_secretsmanager_secret_policy" "terraform_info" {
#  policy     = jsonencode(
#    {
#      "Version": "2012-10-17",
#      "Statement": [
#        {
#          "Effect": "Allow",
#          "Principal": {
#            "AWS": var.ops_role_arn
#          },
#          "Action": "secretsmanager:GetSecretValue",
#          "Resource": aws_secretsmanager_secret.terraform_info.arn
#        }
#      ]
#    }
#  )
#  secret_arn = aws_secretsmanager_secret.terraform_info.arn
#}
