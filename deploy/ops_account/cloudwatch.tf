resource "aws_cloudwatch_dashboard" "app_versions" {
  dashboard_name = "deployed-application-versions"

  dashboard_body = jsonencode(
{
    "widgets": [
        {
            "height": 35,
            "width": 24,
            "y": 0,
            "x": 0,
            "type": "custom",
            "properties": {
                "endpoint": aws_lambda_function.app_versions_cloudwatch_widget.arn,
                "updateOn": {
                    "refresh": true,
                    "resize": true,
                    "timeRange": true
                },
                "params": {}
            }
        }
    ]
}
)
}