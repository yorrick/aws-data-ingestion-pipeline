resource "aws_cloudwatch_dashboard" "app_versions" {
  dashboard_name = "deployed-application-versions"

  dashboard_body = jsonencode(
    {
      "widgets" : [
        {
          "height" : 35,
          "width" : 24,
          "y" : 6,
          "x" : 0,
          "type" : "custom",
          "properties" : {
            "endpoint" : aws_lambda_function.app_versions_cloudwatch_widget.arn,
            "updateOn" : {
              "refresh" : true,
              "resize" : true,
              "timeRange" : true
            },
            "params" : {}
          }
        },
        {
          height     = 6
          properties = {
            markdown = <<-EOT
              # Deployed app versions


              Column | Description
              ----|-----
              Feature flags | List of features enabled in Terraform for environment
              Ingest App | Details about last deployment of Ingest Application, manually or through GH action
              Processing App | Details about last deployment of Processing Application, manually or through GH action
              Terraform resource | Details about last manual provisioning of resources with Terraform

          EOT
          }
          type  = "text"
          width = 24
          x     = 0
          y     = 0
        },
      ]
    }
  )
}