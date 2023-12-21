resource "awscc_xray_resource_policy" "default" {
  policy_name = "XRayAccessForAWSServices"
  policy_document = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Sid": "SNSAccess",
          "Effect": "Allow",
          "Principal": {
            "Service": "sns.amazonaws.com"
          },
          "Action": [
            "xray:PutTraceSegments",
            "xray:GetSamplingRules",
            "xray:GetSamplingTargets"
          ],
          "Resource": "*",
          "Condition": {
            "StringEquals": {
              "aws:SourceAccount": data.aws_caller_identity.current.account_id
            },
            "StringLike": {
              "aws:SourceArn": "arn:aws:sns:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:*"
            }
          }
        }
      ]
    }
  )

  # workaround for bug in provider (always triggers change)
  lifecycle {
    ignore_changes = [
      policy_document,
    ]
  }
}

resource "awscc_xray_sampling_rule" "custom" {
  sampling_rule = {
    rule_name = "Custom"
    resource_arn = "*"
    priority = 5000
    fixed_rate = 0.05
    reservoir_size = 2
    service_name = "*"
    service_type = "*"
    host = "*"
    http_method = "*"
    url_path = "*"
    version = 1
  }
#   {
#      "SamplingRule": {
#        "RuleName": "Default",
#        "RuleARN": "arn:aws:xray:us-east-1:944396068684:sampling-rule/Default",
#        "ResourceARN": "*",
#        "Priority": 10000,
#        "FixedRate": 0.05,
#        "ReservoirSize": 1,
#        "ServiceName": "*",
#        "ServiceType": "*",
#        "Host": "*",
#        "HTTPMethod": "*",
#        "URLPath": "*",
#        "Version": 1,
#        "Attributes": {}
#      },

  lifecycle {
    ignore_changes = [
      sampling_rule
    ]
  }
}
