resource "aws_appconfig_application" "ingest_api" {
  name        = "${terraform.workspace}-ingest_api"
  description = "Ingest API Application"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_appconfig_environment" "ingest_api_main" {
  name           = "${terraform.workspace}-ingest_api_main"
  description    = "Main environment for Ingest API"
  application_id = aws_appconfig_application.ingest_api.id

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_object" "feature_flags" {
  key     = "${terraform.workspace}-telemetry-api-appconfig.json"
  bucket  = aws_s3_bucket.telemetry.id
  content = templatefile("${path.module}/templates/telemetry-api-appconfig.tmpl.json", {
    lock_telemetry_models = var.lock_telemetry_models
  })
  server_side_encryption = "AES256"
}

resource "aws_appconfig_configuration_profile" "ingest_api" {
  application_id     = aws_appconfig_application.ingest_api.id
  description        = "Configuration profile for Ingest API (${terraform.workspace})"
  name               = "${terraform.workspace}-ingest_api"
  # AppConfig hosted configuration, Systems Manager (SSM) document, an SSM Parameter Store parameter, or an Amazon S3 object
  # hosted configuration generates TF changes for each apply (see https://github.com/hashicorp/terraform-provider-aws/issues/20273)
  # SSM parameter store could be an option, but we'd need to combine all FF into a single one to all config can be fetched in a single request
  # S3 objects are interesting because it's simple and all config versions could be kept along the app zip files
  location_uri       = "s3://${aws_s3_object.feature_flags.bucket}/${aws_s3_object.feature_flags.key}"
  # TODO create this in TF
  retrieval_role_arn = "arn:aws:iam::185932304500:role/service-role/AWSAppConfigServiceRole-test_s3_config"

  validator {
    type = "JSON_SCHEMA"

    content = jsonencode({
      "$schema" : "http://json-schema.org/draft-04/schema#",
      "type" : "object",
      "additionalProperties": false,
      "properties" : {
        "model_lock" : {
          "type" : "object",
          "additionalProperties": false,
          "properties" : {
            "enabled" : {
              "type" : "boolean"
            }
          },
          "required" : [
            "enabled"
          ]
        }
      },
      "required" : [
        "model_lock"
      ]
    })
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  model_lock_feature_flag_name = "model_lock"
}

#resource "aws_appconfig_hosted_configuration_version" "feature_flags" {
#  application_id           = aws_appconfig_application.ingest_api.id
#  configuration_profile_id = aws_appconfig_configuration_profile.ingest_api.configuration_profile_id
#  description              = "model_lock feature flag (${terraform.workspace})"
#  content_type             = "application/json"
#
#  content = jsonencode({
#    flags : {
#      model_lock : {
#        name : local.model_lock_feature_flag_name,
#        # we can define attributes for the feature flag here (json schema), or deprecation status
#      },
#    },
#    values : {
#      model_lock : {
#        enabled : var.lock_telemetry_models,
#      },
#    },
#    version : "1"
#  })
#}

resource "aws_appconfig_deployment_strategy" "all_at_once_no_bake_time" {
  name                           = "${terraform.workspace}-all_at_once_no_bake_time"
  description                    = "All at once, no bake time (means no monitoring of cloudwatch alarms and no automatic rollback)"
  deployment_duration_in_minutes = 0
  final_bake_time_in_minutes     = 0
  growth_factor                  = 100
  growth_type                    = "LINEAR"
  replicate_to                   = "NONE"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_appconfig_deployment" "ingest_api" {
  application_id           = aws_appconfig_application.ingest_api.id
  configuration_profile_id = aws_appconfig_configuration_profile.ingest_api.configuration_profile_id
  #  configuration_version    = aws_appconfig_hosted_configuration_version.feature_flags.version_number
  configuration_version    = aws_s3_object.feature_flags.version_id
  deployment_strategy_id   = aws_appconfig_deployment_strategy.all_at_once_no_bake_time.id
  environment_id           = aws_appconfig_environment.ingest_api_main.environment_id

  tags = {
    tf_workspace = terraform.workspace
  }
}