# This is a test of the Audit Manager service
# To finish the setup, please see https://support.console.aws.amazon.com/support/home?region=us-east-1#/case/?displayId=12852563861&language=en
# and https://support.console.aws.amazon.com/support/home?region=us-east-1#/case/?displayId=12721756821&language=en

resource "aws_auditmanager_assessment" "gdpr" {
  count = var.enable_audit_manager ? 1 : 0
  name = "gdpr"
  description = "GDPR assessment based on custom framework"

  assessment_reports_destination {
    destination      = "s3://${module.audit_manager_s3_bucket[0].bucket_name}"
    destination_type = "S3"
  }

  framework_id = aws_auditmanager_framework.gdpr_v1[0].id

  roles {
    role_arn  = tolist(data.aws_iam_roles.sso_admin.arns)[0]
    role_type = "PROCESS_OWNER"
  }

  scope {
    dynamic "aws_accounts" {
      for_each = toset(concat(
        keys(data.external.liveops_facing_accounts.result),
        keys(data.external.phoenix_facing_accounts.result),
        keys(data.external.client_facing_accounts.result),
        [data.aws_caller_identity.current.account_id],
      ))
      content {
        id = aws_accounts.value
      }
    }

    dynamic "aws_services" {
      for_each = toset([
        "iam",
        "s3",
        "athena",
        "config",
        "networkmanager",
        "cloudwatch",
      ])
      content {
        service_name = aws_services.value
      }
    }
  }
}


module "audit_manager_s3_bucket" {
  count = var.enable_audit_manager ? 1 : 0
  source               = "../modules/s3-bucket"
  bucket_name          = "audit-manager-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
  backups_enabled      = true
  backup_bucket_name = "audit-manager-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}.backup-${data.aws_region.backup.name}"

  providers = {
    aws.backup = aws.backup
  }
}


# https://docs.aws.amazon.com/audit-manager/latest/userguide/GDPR.html
resource "aws_auditmanager_framework" "gdpr_v1" {
  count = var.enable_audit_manager ? 1 : 0
  name = "gdpr_v1"

  control_sets {
    name = "Chapter 4 - Controller and Processor"

    controls {
      id = aws_auditmanager_control.Article_25_Data_protection_by_design_and_by_default_1[0].id
    }

    controls {
      id = aws_auditmanager_control.Article_25_Data_protection_by_design_and_by_default_2[0].id
    }
  }
}

resource "aws_auditmanager_control" "Article_25_Data_protection_by_design_and_by_default_1" {
  count = var.enable_audit_manager ? 1 : 0
  name = "Article 25 Data protection by design and by default.1"

  testing_information = <<-EOT
       - Show all root account events over term
       - AWS CloudTrail bucket not public
       - Show all policies with an Allow:*:* and list all principals and services using those policies
  EOT

  dynamic "control_mapping_sources" {
    for_each = toset([
      "IAM_ROOT_ACCESS_KEY_CHECK",
      "ROOT_ACCOUNT_MFA_ENABLED",
      "ROOT_ACCOUNT_HARDWARE_MFA_ENABLED",
      "VPC_FLOW_LOGS_ENABLED",
      "ACCESS_KEYS_ROTATED",
      "IAM_PASSWORD_POLICY",
    ])
    content {
      source_name          = "AWS_Config ${control_mapping_sources.value}"
      source_set_up_option = "System_Controls_Mapping"
      source_type          = "AWS_Config"

      source_keyword {
        keyword_input_type = "SELECT_FROM_LIST"
        keyword_value      = control_mapping_sources.value
      }
    }
  }

  dynamic "control_mapping_sources" {
    for_each = tomap({
      "1.1" = "CIS 1.1"
      "3.14" = "CIS 3.14"
      "Config.1" = "Config.1"
    })

    content {
      source_name          = "AWS_Security_Hub ${control_mapping_sources.value}"
      source_set_up_option = "System_Controls_Mapping"
      source_type          = "AWS_Security_Hub"

      source_keyword {
        keyword_input_type = "SELECT_FROM_LIST"
        keyword_value      = control_mapping_sources.key
      }
    }
  }


}

resource "aws_auditmanager_control" "Article_25_Data_protection_by_design_and_by_default_2" {
  count = var.enable_audit_manager ? 1 : 0
  name = "Article 25 Data protection by design and by default.2"

  testing_information = <<-EOT
       - Show all root account events over term
       - AWS CloudTrail bucket not public
       - Show all policies with an Allow:*:* and list all principals and services using those policies
  EOT

  dynamic "control_mapping_sources" {
    for_each = toset([
      "IAM_ROOT_ACCESS_KEY_CHECK",
      "ROOT_ACCOUNT_MFA_ENABLED",
      "ROOT_ACCOUNT_HARDWARE_MFA_ENABLED",
      "VPC_FLOW_LOGS_ENABLED",
      "ACCESS_KEYS_ROTATED",
      "IAM_PASSWORD_POLICY",
    ])
    content {
      source_name          = "AWS_Config ${control_mapping_sources.value}"
      source_set_up_option = "System_Controls_Mapping"
      source_type          = "AWS_Config"

      source_keyword {
        keyword_input_type = "SELECT_FROM_LIST"
        keyword_value      = control_mapping_sources.value
      }
    }
  }
}
