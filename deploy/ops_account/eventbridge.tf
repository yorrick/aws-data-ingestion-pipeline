
locals {
  regions = [
    data.aws_region.main.name,
    data.aws_region.backup.name,
    data.aws_region.ca-central-1.name,
  ]
}

resource "aws_cloudwatch_event_rule" "security_hub_macie_finding_rule" {
  name        = "security_hub_macie_finding_rule"
  event_pattern = jsonencode({
    "source": ["aws.securityhub"],
    "detail-type": ["Security Hub Findings - Imported"],
    "detail": {
      "findings": {
        "ProductArn": [for region in local.regions : "arn:aws:securityhub:${region}::product/aws/macie"],
        "Types": [{
          "prefix": "Sensitive Data Identifications/PII/SensitiveData:"
        }],
        "Resources": {
          "Tags": {
            "type": [
              # do not update this without updating s3 bucket tags in environment
              "raw-data"
            ]
          }
        },
        "FindingProviderFields": {
          "Severity": {
            "Normalized": [{
              # 40 => MEDIUM
              "numeric": [">=", 40]
            }]
          }
        }
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "security_hub_macie_finding_rule_target" {
  rule      = aws_cloudwatch_event_rule.security_hub_macie_finding_rule.name
  target_id = "security_hub_macie_finding_rule_target"
  arn       = awscc_ssmincidents_response_plan.security_hub_finding_response_plan.arn
  role_arn  = aws_iam_role.event_bridge_role.arn
}





# TODO remove this rule once we have made sure the macie rule is working through security hub
resource "aws_cloudwatch_event_rule" "config_compliance_failure_rule" {
  name        = "config_compliance_failure_rule"
  event_pattern = jsonencode({
    "source": ["aws.config"],
    "detail-type": ["Config Rules Compliance Change"],
    "detail": {
      "newEvaluationResult": {
        "complianceType": ["NON_COMPLIANT"]
      }
    }
  })
}
# TODO remove this rule target once we have made sure the macie rule is working through security hub
resource "aws_cloudwatch_event_target" "config_compliance_failure_rule_target" {
  rule      = aws_cloudwatch_event_rule.config_compliance_failure_rule.name
  target_id = "config_compliance_failure_rule_target"
  arn       = awscc_ssmincidents_response_plan.security_hub_finding_response_plan.arn
  role_arn  = aws_iam_role.event_bridge_role.arn
}



resource "aws_cloudwatch_event_rule" "security_hub_config_finding_rule" {
  name        = "security_hub_config_finding_rule"
  event_pattern = jsonencode({
    "source": ["aws.securityhub"],
    "detail-type": ["Security Hub Findings - Imported"],
    "detail": {
      "findings": {
        "ProductArn": [for region in local.regions : "arn:aws:securityhub:${region}::product/aws/config"],
        "Compliance": {
          "Status": ["FAILED"]
        },
        "FindingProviderFields": {
          "Severity": {
            "Normalized": [{
              # 40 => MEDIUM
              "numeric": [">=", 40]
            }]
          }
        }
      }
    }
  })
}


resource "aws_cloudwatch_event_target" "security_hub_config_finding_rule_target" {
  rule      = aws_cloudwatch_event_rule.security_hub_config_finding_rule.name
  target_id = "security_hub_config_finding_rule_target"
  arn       = awscc_ssmincidents_response_plan.security_hub_finding_response_plan.arn
  role_arn = aws_iam_role.event_bridge_role.arn
}



resource "aws_iam_role" "event_bridge_role" {
  name = "event_bridge_role"
  assume_role_policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "events.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
  })
}

resource "aws_iam_policy" "start_incident_policy" {
  name = "start_incident_policy"
  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ssm-incidents:StartIncident"
            ],
            "Resource": [
                awscc_ssmincidents_response_plan.security_hub_finding_response_plan.arn
            ]
        }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "event_bridge_role_start_incident_policy_attachment" {
  role       = aws_iam_role.event_bridge_role.name
  policy_arn = aws_iam_policy.start_incident_policy.arn
}
