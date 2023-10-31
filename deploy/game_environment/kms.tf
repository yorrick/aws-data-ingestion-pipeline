resource "aws_kms_alias" "cloudwatch_log_group" {
  target_key_id = aws_kms_key.cloudwatch_log_group.id
  name = "alias/cloudwatch-log-group-${terraform.workspace}"
}

resource "aws_kms_key" "cloudwatch_log_group" {
  description             = "CloudWatch Log Group key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    application = "hydra-telemetry-aws-global"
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


resource "aws_kms_alias" "ingest_app_data_hashing" {
  target_key_id = aws_kms_key.ingest_app_data_hashing.id
  name = "alias/ingest-app-data-hashing-${terraform.workspace}"
}

data "aws_iam_policy_document" "ingest_app_data_hashing" {
  source_policy_documents = concat([
      data.aws_iam_policy_document.allow_current_account.json,
      data.aws_iam_policy_document.allow_secretmanager.json,
      module.ingest_lambda_access_to_secrets_manager_for_hashing.policy_document
    ],
  )
}

module "ingest_lambda_access_to_secrets_manager_for_hashing" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions = [
    "kms:Decrypt",
    "kms:Encrypt",
    "kms:GenerateDataKey",
  ]
  secret_arn = "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.hash_salts_secret.secret_name}-??????"
  principals_identifiers = [aws_iam_role.telemetry_lambda.arn]
}

resource "aws_kms_key" "ingest_app_data_hashing" {
  description             = "CMK for ingest app data hashing salts (${terraform.workspace})"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = {
    protects-pii = "true"
    application = "hydra-telemetry-aws-ingest"
  }

  policy = data.aws_iam_policy_document.ingest_app_data_hashing.json
  multi_region            = true
}


resource "aws_kms_alias" "ingest_app_data_hashing_backup" {
  target_key_id = aws_kms_replica_key.ingest_app_data_hashing.id
  name = "alias/ingest-app-data-hashing-${terraform.workspace}"

  provider = aws.backup
}

resource "aws_kms_replica_key" "ingest_app_data_hashing" {
  description             = "CMK for ingest app data hashing salts (${terraform.workspace})"
  deletion_window_in_days = 30
  primary_key_arn         = aws_kms_key.ingest_app_data_hashing.arn

  provider = aws.backup
}





resource "aws_kms_alias" "ingest_app_data_encryption" {
  target_key_id = aws_kms_key.ingest_app_data_encryption.id
  name = "alias/ingest-app-data-encryption-${terraform.workspace}"
}

# TODO add alarm for when key is about to be deleted
# TODO add alarm for when decrypt is called by non-ingest-app
# TODO check KMS multi-region keys
resource "aws_kms_key" "ingest_app_data_encryption" {
  description             = "CMK for ingest app data encryption (${terraform.workspace})"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = {
    protects-pii = "true"
    application = "hydra-telemetry-aws-ingest"
  }

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Sid": "Enable IAM User Permissions",
          "Effect" : "Allow",
          "Principal" : {
            "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          },
          "Action" : "kms:*",
          "Resource" : "*",
        },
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
    sid    = "Enable IAM access"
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
  description             = "Secrets Manager key (${terraform.workspace}) to store TERRAFORM_INFO, INGEST_API_APP, PROCESSING_APP, ANALYTICS_INFO secrets"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    application = "hydra-telemetry-aws-global"
  }

  policy = data.aws_iam_policy_document.secrets_manager.json
}
