resource "aws_kms_alias" "data_encryption" {
  target_key_id = aws_kms_key.data_encryption.id
  name = "alias/data_encryption-${terraform.workspace}"
}

resource "aws_kms_key" "data_encryption" {
  description             = "CloudWatch Log Group key (${terraform.workspace})"
  deletion_window_in_days = 10
  # enable key rotation so CMK is refreshed every year
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
    # TODO use this tag in an SCP to deny access to this key to anyone but admins and ingest|export lambda role (ingest should only be able to generate data keys, export should only be able to decrypt data keys)
    # TODO maybe only admins should be able to tag kms keys?
    # TODO put an alarm on this key to alert if key is scheduled for deletion
    # TODO put an alarm on this key to alert if suspect decrypt operations are happening
    usage = "data_encryption"
  }
}


resource "aws_kms_alias" "cloudwatch_log_group" {
  target_key_id = aws_kms_key.cloudwatch_log_group.id
  name = "alias/cloudwatch-log-group-${terraform.workspace}"
}

resource "aws_kms_key" "cloudwatch_log_group" {
  description             = "CloudWatch Log Group key (${terraform.workspace})"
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
          "Principal": { "Service": "logs.${var.environment_region}.amazonaws.com" },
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


resource "aws_kms_alias" "secrets_manager" {
  target_key_id = aws_kms_key.secrets_manager.id
  name = "alias/secrets-manager-${terraform.workspace}"
}

data "aws_iam_policy_document" "secrets_manager" {
  source_policy_documents = concat([
      data.aws_iam_policy_document.allow_current_account.json,
      data.aws_iam_policy_document.allow_secretmanager.json,
      module.org_access_to_terraform_info_secret.policy_document,
      module.org_access_to_ingest_api_app_secret.policy_document,
      module.org_access_to_processing_app_secret.policy_document,
      module.org_access_to_analytics_info_secret.policy_document,
      module.github_action_access_to_ingest_api_app_secret.policy_document,
      module.github_action_access_to_processing_app_secret.policy_document,
    ],
    var.create_ecs_resources ? [module.dbt_access_to_processing_app_secret[0].policy_document] : []
  )
}

data "aws_iam_policy_document" "allow_current_account" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
      type        = "AWS"
    }
    actions = [
      "kms:*",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "allow_secretmanager" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["secretsmanager.${var.environment_region}.amazonaws.com"]
      type        = "Service"
    }
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]
  }
}


module "org_access_to_terraform_info_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.terraform_info_secret.secret_name}-??????"
  ou_path = local.operations_ou_path
}

module "org_access_to_ingest_api_app_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????"
  ou_path = local.operations_ou_path
}

module "org_access_to_processing_app_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
  ou_path = local.operations_ou_path
}

module "org_access_to_analytics_info_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.analytics_info_secret.secret_name}-??????"
  ou_path = local.operations_ou_path
}

module "github_action_access_to_ingest_api_app_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:*"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????"
  principals_identifiers = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]
}

module "github_action_access_to_processing_app_secret" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:*"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
  principals_identifiers = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]
}

module "dbt_access_to_processing_app_secret" {
  count = var.create_ecs_resources ? 1 : 0
  source = "../modules/kms-policy-for-secrets-manager"

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
  principals_identifiers = [module.dbt_processing[0].dbt_execution_role_arn]
}

resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }

  policy = data.aws_iam_policy_document.secrets_manager.json
}
