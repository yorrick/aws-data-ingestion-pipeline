resource "aws_auditmanager_assessment" "gdpr" {
  name = "gdpr"

  assessment_reports_destination {
    # TODO create bucket in TF
    destination      = "s3://audit-manager-899095441857-us-east-1"
    destination_type = "S3"
  }

  framework_id = aws_auditmanager_framework.gdpr_v1.id

  roles {
    role_arn  = tolist(data.aws_iam_roles.sso_admin.arns)[0]
    role_type = "PROCESS_OWNER"
  }

  scope {
    dynamic "aws_accounts" {
      for_each = toset([
        # TODO do not hardcode this
        "663016125506",
        "899095441857",
      ])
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
      ])
      content {
        service_name = aws_services.value
      }
    }
  }
}





resource "aws_auditmanager_framework" "gdpr_v1" {
  name = "gdpr_v1"

  control_sets {
    name = "Chapter 4 - Controller and Processor"

    controls {
      id = aws_auditmanager_control.Article_25_Data_protection_by_design_and_by_default_1.id
    }

    controls {
      id = aws_auditmanager_control.Article_25_Data_protection_by_design_and_by_default_2.id
    }
  }
}

resource "aws_auditmanager_control" "Article_25_Data_protection_by_design_and_by_default_1" {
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
}

resource "aws_auditmanager_control" "Article_25_Data_protection_by_design_and_by_default_2" {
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
