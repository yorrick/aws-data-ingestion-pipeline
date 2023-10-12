resource "aws_organizations_organization" "phoenix" {
  aws_service_access_principals = [
    "backup.amazonaws.com",
    "compute-optimizer.amazonaws.com",
    "config.amazonaws.com",
    "config-multiaccountsetup.amazonaws.com",
    "controltower.amazonaws.com",
    "health.amazonaws.com",
    "reporting.trustedadvisor.amazonaws.com",
    "sso.amazonaws.com",
    "member.org.stacksets.cloudformation.amazonaws.com",
    "ram.amazonaws.com",
    "cloudtrail.amazonaws.com",
    "reachabilityanalyzer.networkinsights.amazonaws.com",
    "access-analyzer.amazonaws.com",
    "fms.amazonaws.com",
    "ipam.amazonaws.com",
    "securityhub.amazonaws.com",
    "auditmanager.amazonaws.com",
    "guardduty.amazonaws.com",
    "malware-protection.guardduty.amazonaws.com",
    "macie.amazonaws.com",
    "tagpolicies.tag.amazonaws.com",
  ]
  enabled_policy_types = [
    "BACKUP_POLICY",
    "SERVICE_CONTROL_POLICY",
    "TAG_POLICY",
  ]
  feature_set = "ALL"
}

resource "aws_organizations_organizational_unit" "liveops_facing_products" {
  name      = "Liveops facing products"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_organizational_unit" "phoenix_facing_products" {
  name      = "Phoenix facing products"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_organizational_unit" "client_facing_products" {
  name      = "Client facing products"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_organizational_unit" "operations" {
  name      = "Operations"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

# We can attach 5 policies max to an OU so we need policies that do a bit of everything
resource "aws_organizations_policy" "global_scp" {
  name = "global_scp"
  description = "Deny access to ops bucket that store Terraform state files, unless you're an Admin or a CloudFormation StackSet, and prevent KMS key deletion"
  type = "SERVICE_CONTROL_POLICY"

  content = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Condition": {
        "ForAllValues:ArnNotLike": {
          "aws:PrincipalARN": [
            "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*",
            # this is the role used by CF StackSets to provision resources in member accounts
            "arn:aws:iam::*:role/stacksets-exec-*",
          ]
        }
      },
      "Action": [
        "s3:*"
      ],
      "Resource": [
        "arn:aws:s3:::phxlabs-*-ops",
        "arn:aws:s3:::phxlabs-ops-*-us-east-1",
      ],
      "Effect": "Deny"
    },
    {
        "Action": [
          "kms:ScheduleKeyDeletion",
        ],
        "Resource": [
          "arn:aws:kms:*:*:key/*"
        ],
        "Effect": "Deny"
    },
    {
        "Action": [
          "s3:Delete*",
          "s3:PutBucketVersioning",
        ],
        "Resource": [
          "*",
        ],
        "Effect": "Deny"
        "Condition": {
          "StringEquals": {
            "aws:RequestedRegion": data.aws_region.us-west-2.name
          }
        }
    },
  ]
}
)
}

resource "aws_organizations_policy_attachment" "global_scp_liveops_facing_products" {
  policy_id = aws_organizations_policy.global_scp.id
  target_id = aws_organizations_organizational_unit.liveops_facing_products.id
}

resource "aws_organizations_policy_attachment" "global_scp_phoenix_facing_products" {
  policy_id = aws_organizations_policy.global_scp.id
  target_id = aws_organizations_organizational_unit.phoenix_facing_products.id
}

resource "aws_organizations_policy_attachment" "global_scp_client_facing_products" {
  policy_id = aws_organizations_policy.global_scp.id
  target_id = aws_organizations_organizational_unit.client_facing_products.id
}


# this will prevent even root users to create other IAM users
resource "aws_organizations_policy" "prevent_user_creation" {
  name        = "prevent_user_creation"
  description = "Prevent everyone from creating IAM users"
  type        = "SERVICE_CONTROL_POLICY"

  content = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Action": [
                  "iam:CreateUser",
                  "iam:CreateAccessKey"
              ],
              "Resource": [
                  "*"
              ],
              "Effect": "Deny",
          }
      ]
    }
  )
}

resource "aws_organizations_policy_attachment" "prevent_user_creation_client_facing_products" {
  policy_id = aws_organizations_policy.prevent_user_creation.id
  target_id = aws_organizations_organizational_unit.client_facing_products.id
}

resource "aws_organizations_policy_attachment" "prevent_user_creation_phoenix_facing_products" {
  policy_id = aws_organizations_policy.prevent_user_creation.id
  target_id = aws_organizations_organizational_unit.phoenix_facing_products.id
}

resource "aws_organizations_policy" "organization_tag_policy" {
  name       = "organization_tag_policy"
  description = "Organization tag policy"
  type       = "TAG_POLICY"

  content = jsonencode({
    "tags": {
      for tag in concat(var.allowed_tag_keys, var.cost_explorer_enabled_tags) :
        tag => {
          "tag_key": {
              "@@assign": tag
          }
        }
    }
  }
  )
}

resource "aws_organizations_policy_attachment" "organization_tag_policy" {
  policy_id = aws_organizations_policy.organization_tag_policy.id
  target_id = aws_organizations_organization.phoenix.roots[0].id
}


resource "aws_organizations_policy" "protect_resources_containing_pii_data" {
  name        = "protect_resources_containing_pii_data"
  description = "Prevent non admin users from accessing resources that contain pii data"
  type        = "SERVICE_CONTROL_POLICY"

  content = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Sid": "protectlogsthatcontainpiidata",
              # multiple conditions are ANDed together
              "Condition": {
                # if you're not an admin
                "ArnNotLike": {
                  "aws:PrincipalARN": "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*"
                },
                # and you not tagged as having access to pii data
                "StringNotEqualsIgnoreCase": {
                  # https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-principaltag
                  "aws:PrincipalTag/access-pii": "true"
                }
                # and you try to access a resource that is tagged as containing pii data
                "StringEqualsIgnoreCase": {
                  # https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatchlogs.html#amazoncloudwatchlogs-policy-keys
                  "aws:ResourceTag/contains-pii": "true"
                }
              },
              # access is denied
              "Effect": "Deny",
              "Action": [
                  "logs:*",
#                  "glue:*",
              ],
              "Resource": [
                  "arn:aws:logs:*:*:log-group:*",
#                  "arn:aws:glue:*:*:table/*",
              ],
          },
		  {
            "Sid": "protectdataencryptionkeys",
			"Action": [
				"kms:*"
			],
			"Condition": {
                # multiple conditions are ANDed together
				"ArnNotLike": {
					"aws:PrincipalARN": "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*"
				},
                "StringNotEqualsIgnoreCase": {
                  # https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-principaltag
                  "aws:PrincipalTag/access-pii": "true"
                }
				"StringEqualsIgnoreCase": {
                    # https://docs.aws.amazon.com/service-authorization/latest/reference/list_awskeymanagementservice.html#awskeymanagementservice-policy-keys
					"aws:ResourceTag/protects-pii": "true"
				}
			},
			"Effect": "Deny",
			"Resource": [
				"arn:aws:kms:*:*:key/*"
			]
		}
      ]
    }
  )
}

resource "aws_organizations_policy_attachment" "protect_resources_containing_pii_data" {
  policy_id = aws_organizations_policy.protect_resources_containing_pii_data.id
  target_id = aws_organizations_organization.phoenix.roots[0].id
}


locals {
  ops_account_id = [for account in data.aws_organizations_organization.org.non_master_accounts: account.id if account.name == "ops"][0]
}

resource "aws_organizations_delegated_administrator" "firewall_manager" {
  account_id        = local.ops_account_id
  service_principal = "fms.amazonaws.com"
}

resource "aws_organizations_delegated_administrator" "config" {
  account_id        = local.ops_account_id
  service_principal = "config.amazonaws.com"
}

resource "aws_organizations_delegated_administrator" "config_multiaccountsetup" {
  account_id        = local.ops_account_id
  service_principal = "config-multiaccountsetup.amazonaws.com"
}

resource "aws_auditmanager_organization_admin_account_registration" "ops" {
  admin_account_id = local.ops_account_id
}

# When you first choose a Security Hub administrator account, Security Hub calls Organizations to make that account the delegated administrator account for Security Hub. Please note that delegated administrator that is created for security hub in Organization is global but the Security Hub administrator is regional.
# It is therefore not necessary to have a "aws_organizations_delegated_administrator" resource for Security Hub
# https://docs.aws.amazon.com/securityhub/latest/userguide/designate-orgs-admin-account.html
# https://support.console.aws.amazon.com/support/home?region=us-east-1#/case/?displayId=12687981321&language=en
# Provision in the only 3 regions we use
# There's no way to have dynamic provider blocks, so we have to hardcode the regions https://support.hashicorp.com/hc/en-us/articles/6304194229267-Dynamic-provider-configuration
resource "aws_securityhub_organization_admin_account" "ops_main_region" {
  admin_account_id = local.ops_account_id
  provider = aws.main
  depends_on = [aws_organizations_organization.phoenix]
}

resource "aws_securityhub_organization_admin_account" "ops_us-west-2_region" {
  admin_account_id = local.ops_account_id
  provider = aws.us-west-2
  depends_on = [aws_organizations_organization.phoenix, aws_securityhub_organization_admin_account.ops_main_region]
}

resource "aws_securityhub_organization_admin_account" "ops_ca-central-1_region" {
  admin_account_id = local.ops_account_id
  provider = aws.ca-central-1
  depends_on = [aws_organizations_organization.phoenix, aws_securityhub_organization_admin_account.ops_us-west-2_region]
}

#resource "aws_organizations_delegated_administrator" "securityhub" {
#  account_id        = local.ops_account_id
#  service_principal = "securityhub.amazonaws.com"
#}


#A delegated administrator is Regional (https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_organizations.html)
resource "aws_guardduty_organization_admin_account" "ops" {
  depends_on = [aws_organizations_organization.phoenix]
  admin_account_id = local.ops_account_id
  provider = aws.main
}

resource "aws_guardduty_organization_admin_account" "ops_us-west-2" {
  depends_on = [aws_organizations_organization.phoenix]
  admin_account_id = local.ops_account_id
  provider = aws.us-west-2
}

resource "aws_guardduty_organization_admin_account" "ops_ca-central-1" {
  depends_on = [aws_organizations_organization.phoenix]
  admin_account_id = local.ops_account_id
  provider = aws.ca-central-1
}
