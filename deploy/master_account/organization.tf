resource "aws_organizations_organization" "phoenix" {
  aws_service_access_principals = [
    "backup.amazonaws.com",
    "compute-optimizer.amazonaws.com",
    "config.amazonaws.com",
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
  ]
  enabled_policy_types = [
    "BACKUP_POLICY",
    "SERVICE_CONTROL_POLICY",
    "TAG_POLICY",
  ]
}

resource "aws_organizations_organizational_unit" "products_dev" {
  name      = "Phoenix facing products"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_organizational_unit" "products_prod" {
  name      = "Client facing products"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_organizational_unit" "operations" {
  name      = "Operations"
  parent_id = aws_organizations_organization.phoenix.roots[0].id
}

resource "aws_organizations_policy" "deny_ops_bucket_access" {
  name = "deny_ops_bucket_access"
  description = "Deny access to ops bucket that store Terraform state files, unless you're an Admin or a CloudFormation StackSet"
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
    }
  ]
}
)
}

resource "aws_organizations_policy_attachment" "deny_ops_bucket_access_dev" {
  policy_id = aws_organizations_policy.deny_ops_bucket_access.id
  target_id = aws_organizations_organizational_unit.products_dev.id
}

resource "aws_organizations_policy_attachment" "deny_ops_bucket_access_prod" {
  policy_id = aws_organizations_policy.deny_ops_bucket_access.id
  target_id = aws_organizations_organizational_unit.products_prod.id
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

resource "aws_organizations_policy_attachment" "prevent_user_creation_prod" {
  policy_id = aws_organizations_policy.prevent_user_creation.id
  target_id = aws_organizations_organizational_unit.products_prod.id
}
