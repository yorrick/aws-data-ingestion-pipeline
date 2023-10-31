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