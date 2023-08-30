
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

resource "aws_cloudwatch_event_target" "config_compliance_failure_rule_target" {
  rule      = aws_cloudwatch_event_rule.config_compliance_failure_rule.name
  target_id = "SendToSNS"
  arn       = awscc_ssmincidents_response_plan.organization_config_compliance_failure_response_plan.arn
  role_arn = aws_iam_role.config_compliance_failure_role.arn
}

resource "aws_iam_role" "config_compliance_failure_role" {
  name = "config_compliance_failure_role"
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

resource "aws_iam_policy" "config_compliance_failure_role_policy" {
  name = "config_compliance_failure_role_policy"
  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ssm-incidents:StartIncident"
            ],
            "Resource": [
                awscc_ssmincidents_response_plan.organization_config_compliance_failure_response_plan.arn
            ]
        }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "config_compliance_failure_role_policy_attachment" {
  role       = aws_iam_role.config_compliance_failure_role.name
  policy_arn = aws_iam_policy.config_compliance_failure_role_policy.arn
}
