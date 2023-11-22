resource "aws_fms_policy" "liveops_api" {
  name                = "liveops_api"
  # indicates if the policy should automatically applied to resources that already exist in the account
  remediation_enabled = true
  resource_type       = "AWS::CloudFront::Distribution"

  # protect all API Gateway stages that are tagged with "waf_telemetry_api_protection = true"
  resource_tags = {
    waf_liveops_api_protection = true
  }

  exclude_resource_tags = false

  # https://github.com/hashicorp/terraform-provider-aws/issues/17821
  security_service_policy_data {
    type = "WAFV2"

    managed_service_data = jsonencode({
      type = "WAFV2"

      customRequestHandling = null
      customResponse        = null

      loggingConfiguration = {
        logDestinationConfigs = [
          aws_kinesis_firehose_delivery_stream.wafrulesdb.arn
        ]
        loggingFilterConfigs = null
        redactedFields       = []
      }
      sampledRequestsEnabledForDefaultActions = null

      # first match stops evaluation (https://docs.aws.amazon.com/waf/latest/developerguide/web-acl-processing-order.html)
      preProcessRuleGroups = [
        # custom rule group comes first so we apply rules like 'allow everything from internal IPs'
        {
          ruleGroupType  = "RuleGroup"
          ruleGroupArn   = aws_wafv2_rule_group.liveops_api.arn
          overrideAction = {
            type = "NONE"
          }
          excludeRules               = []
          managedRuleGroupIdentifier = null
          sampledRequestsEnabled     = null
        },
        {
          excludeRules               = []
          managedRuleGroupIdentifier = {
            managedRuleGroupName = "AWSManagedRulesKnownBadInputsRuleSet"
            vendorName           = "AWS"
            version              = null
            versionEnabled       = null
          }
          overrideAction = {
            type = "NONE"
          }
          ruleGroupArn           = null
          ruleGroupType          = "ManagedRuleGroup"
          sampledRequestsEnabled = true
        },
        {
          excludeRules               = []
          managedRuleGroupIdentifier = {
            managedRuleGroupName = "AWSManagedRulesCommonRuleSet"
            vendorName           = "AWS"
            version              = null
            versionEnabled       = null
          }
          overrideAction = {
            type = "NONE"
          }
          ruleGroupArn           = null
          ruleGroupType          = "ManagedRuleGroup"
          sampledRequestsEnabled = true
        },
      ]
      postProcessRuleGroups = []
      defaultAction         = {
        type = "ALLOW"
      }
      overrideCustomerWebACLAssociation = false
    })
  }

  delete_unused_fm_managed_resources = true
  include_map {
    # all immediate children of the root
#    orgunit = [for ou in data.aws_organizations_organizational_units.org_units.children : ou.id]
    orgunit = [
      local.liveops_facing_ou_id,
      local.phoenix_facing_ou_id,
      local.client_facing_ou_id,
    ]
  }
}

resource "aws_wafv2_rule_group" "liveops_api" {
  name        = "liveops_api"
  description = "Rule group for liveops API"
  scope       = "CLOUDFRONT"
  capacity    = 100

#  rule {
#    name     = "allow-internal"
#    priority = 0
#
#    action {
#      allow {}
#    }
#
#    statement {
#      ip_set_reference_statement {
#        arn = aws_wafv2_ip_set.phoenix_internal.arn
#      }
#    }
#
#    visibility_config {
#      cloudwatch_metrics_enabled = true
#      metric_name                = "allow-internal"
#      sampled_requests_enabled   = false
#    }
#  }

  rule {
    name     = "rate-limit-external-ips"
    priority = 20

    action {
      block {}
    }

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        # per 5 minutes => 1 event / second
        limit              = 100

#        scope_down_statement {
#          not_statement {
#            statement {
#              ip_set_reference_statement {
#                arn = aws_wafv2_ip_set.phoenix_internal_cloudfront.arn
#              }
#            }
#          }
#        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-external-ips"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "allow-options-http-requests"
    priority = 2

    action {
      allow {}
    }

    statement {
      byte_match_statement {
        positional_constraint = "EXACTLY"
        search_string         = "OPTIONS"

        text_transformation {
          priority = 0
          type     = "NONE"
        }

        field_to_match {
          method {}
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "allow-options-http-requests"
      sampled_requests_enabled   = false
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "telemetry_api"
    sampled_requests_enabled   = true
  }
}


resource "aws_fms_policy" "telemetry_api" {
  name                = "telemetry_api"
  # indicates if the policy should automatically applied to resources that already exist in the account
  remediation_enabled = true
  resource_type       = "AWS::ApiGateway::Stage"

  # protect all API Gateway stages that are tagged with "waf_telemetry_api_protection = true"
  resource_tags = {
    waf_telemetry_api_protection = true
  }

  exclude_resource_tags = false

  # https://github.com/hashicorp/terraform-provider-aws/issues/17821
  security_service_policy_data {
    type = "WAFV2"

    managed_service_data = jsonencode({
      type = "WAFV2"

      customRequestHandling = null
      customResponse        = null

      loggingConfiguration = {
        logDestinationConfigs = [
          aws_kinesis_firehose_delivery_stream.wafrulesdb.arn
        ]
        loggingFilterConfigs = null
        redactedFields       = []
      }
      sampledRequestsEnabledForDefaultActions = null

      # first match stops evaluation (https://docs.aws.amazon.com/waf/latest/developerguide/web-acl-processing-order.html)
      preProcessRuleGroups = [
        # custom rule group comes first so we apply rules like 'allow everything from internal IPs'
        {
          ruleGroupType  = "RuleGroup"
          ruleGroupArn   = aws_wafv2_rule_group.telemetry_api.arn
          overrideAction = {
            type = "NONE"
          }
          excludeRules               = []
          managedRuleGroupIdentifier = null
          sampledRequestsEnabled     = null
        },
        #        {
        #          excludeRules               = []
        #          managedRuleGroupIdentifier = {
        #            managedRuleGroupName = "AWSManagedRulesCommonRuleSet"
        #            vendorName           = "AWS"
        #            version              = null
        #            versionEnabled       = false
        #          }
        #          overrideAction = {
        #            type = "NONE"
        #          }
        #          ruleGroupArn           = null
        #          ruleGroupType          = "ManagedRuleGroup"
        #          sampledRequestsEnabled = true
        #        },
        {
          excludeRules               = []
          managedRuleGroupIdentifier = {
            managedRuleGroupName = "AWSManagedRulesKnownBadInputsRuleSet"
            vendorName           = "AWS"
            version              = null
            versionEnabled       = null
          }
          overrideAction = {
            type = "NONE"
          }
          ruleGroupArn           = null
          ruleGroupType          = "ManagedRuleGroup"
          sampledRequestsEnabled = true
        },
      ]
      postProcessRuleGroups = []
      defaultAction         = {
        type = "ALLOW"
      }
      overrideCustomerWebACLAssociation = false
    })
  }

  delete_unused_fm_managed_resources = true
  include_map {
#    orgunit = [for ou in data.aws_organizations_organizational_units.org_units.children : ou.id]
    orgunit = [
      local.liveops_facing_ou_id,
      local.phoenix_facing_ou_id,
      local.client_facing_ou_id,
    ]
  }
}

# implement changes here first before applying to the telemetry_api policy so we don't interrupt production traffic
resource "aws_fms_policy" "telemetry_api_test" {
  name                = "telemetry_api_test"
  # indicates if the policy should automatically applied to resources that already exist in the account
  remediation_enabled = true
  resource_type       = "AWS::ApiGateway::Stage"

  # protect all API Gateway stages that are tagged with "waf_telemetry_api_protection_test = true"
  resource_tags = {
    waf_telemetry_api_protection_test = true
  }

  exclude_resource_tags = false

  # https://github.com/hashicorp/terraform-provider-aws/issues/17821
  security_service_policy_data {
    type = "WAFV2"

    managed_service_data = jsonencode({
      type = "WAFV2"

      customRequestHandling = null
      customResponse        = null

      loggingConfiguration = {
        logDestinationConfigs = [
          aws_kinesis_firehose_delivery_stream.wafrulesdb.arn
        ]
        loggingFilterConfigs = null
        redactedFields       = []
      }
      sampledRequestsEnabledForDefaultActions = null

      # first match stops evaluation (https://docs.aws.amazon.com/waf/latest/developerguide/web-acl-processing-order.html)
      preProcessRuleGroups = [
        # custom rule group comes first so we apply rules like 'allow everything from internal IPs'
        {
          ruleGroupType  = "RuleGroup"
          ruleGroupArn   = aws_wafv2_rule_group.telemetry_api_test.arn
          overrideAction = {
            type = "NONE"
          }
          excludeRules               = []
          managedRuleGroupIdentifier = null
          sampledRequestsEnabled     = null
        },
        #        {
        #          excludeRules               = []
        #          managedRuleGroupIdentifier = {
        #            managedRuleGroupName = "AWSManagedRulesCommonRuleSet"
        #            vendorName           = "AWS"
        #            version              = null
        #            versionEnabled       = false
        #          }
        #          overrideAction = {
        #            type = "NONE"
        #          }
        #          ruleGroupArn           = null
        #          ruleGroupType          = "ManagedRuleGroup"
        #          sampledRequestsEnabled = true
        #        },
        {
          excludeRules               = []
          managedRuleGroupIdentifier = {
            managedRuleGroupName = "AWSManagedRulesKnownBadInputsRuleSet"
            vendorName           = "AWS"
            version              = null
            versionEnabled       = null
          }
          overrideAction = {
            type = "NONE"
          }
          ruleGroupArn           = null
          ruleGroupType          = "ManagedRuleGroup"
          sampledRequestsEnabled = true
        },
      ]
      postProcessRuleGroups = []
      defaultAction         = {
        type = "ALLOW"
      }
      overrideCustomerWebACLAssociation = false
    })
  }

  delete_unused_fm_managed_resources = true
  include_map {
    # all immediate children of the root
#    orgunit = [for ou in data.aws_organizations_organizational_units.org_units.children : ou.id]
    orgunit = [
      local.liveops_facing_ou_id,
      local.phoenix_facing_ou_id,
      local.client_facing_ou_id,
    ]
  }
}


resource "aws_wafv2_rule_group" "telemetry_api" {
  name        = "telemetry_api"
  description = "Rule group for telemetry API"
  scope       = "REGIONAL"
  capacity    = 100

  rule {
    name     = "allow-internal"
    priority = 0

    action {
      allow {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.phoenix_internal.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "allow-internal"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "allow-options-http-requests"
    priority = 2

    action {
      allow {}
    }

    statement {
      byte_match_statement {
        positional_constraint = "EXACTLY"
        search_string         = "OPTIONS"

        text_transformation {
          priority = 0
          type     = "NONE"
        }

        field_to_match {
          method {}
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "allow-options-http-requests"
      sampled_requests_enabled   = false
    }
  }

  # block requests that do not have an API key. Blocking at WAF level costs $0.60/M requests, doing the same at API Gateway level costs $3.50/M requests
  rule {
    name     = "block-requests-with-no-api-key"
    priority = 5

    action {
      block {}
    }

    statement {
      not_statement {
        statement {
          size_constraint_statement {
            comparison_operator = "GT"
            size                = 0

            field_to_match {
              single_header {
                name = "x-api-key"
              }
            }

            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "block-requests-with-no-api-key"
      sampled_requests_enabled   = true
    }
  }

  #  rule {
  #    name     = "geo-ip-blacklist"
  #    priority = 10
  #
  #    action {
  #      block {
  #      }
  #    }
  #
  #    statement {
  #
  #      geo_match_statement {
  #        country_codes = [
  #          "FR",
  #        ]
  #      }
  #    }
  #
  #    visibility_config {
  #      cloudwatch_metrics_enabled = true
  #      metric_name                = "geo-ip-blacklist"
  #      sampled_requests_enabled   = true
  #    }
  #  }

  rule {
    name     = "rate-limit-external-ips"
    priority = 20

    action {
      block {}
    }

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        # per 5 minutes => 17 events / second
        limit              = 5000

        scope_down_statement {
          not_statement {
            statement {
              ip_set_reference_statement {
                arn = aws_wafv2_ip_set.phoenix_internal.arn
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-external-ips"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "protect-model-api"
    priority = 100

    action {
      block {}
    }

    statement {
      and_statement {
        statement {
          not_statement {
            statement {
              ip_set_reference_statement {
                arn = aws_wafv2_ip_set.phoenix_internal.arn
              }
            }
          }
        }
        statement {
          byte_match_statement {
            positional_constraint = "CONTAINS"
            search_string         = "/v1/model"
            field_to_match {
              uri_path {}
            }
            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "protect-model-api"
      sampled_requests_enabled   = false
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "telemetry_api"
    sampled_requests_enabled   = true
  }
}

# implement changes here first before applying to the telemetry_api policy so we don't interrupt production traffic
resource "aws_wafv2_rule_group" "telemetry_api_test" {
  name        = "telemetry_api_test"
  description = "Rule group for telemetry API - TEST"
  scope       = "REGIONAL"
  capacity    = 100

  rule {
    name     = "allow-internal"
    priority = 0

    action {
      allow {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.phoenix_internal.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "allow-internal"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "allow-options-http-requests"
    priority = 2

    action {
      allow {}
    }

    statement {
      byte_match_statement {
        positional_constraint = "EXACTLY"
        search_string         = "OPTIONS"

        text_transformation {
          priority = 0
          type     = "NONE"
        }

        field_to_match {
          method {}
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "allow-options-http-requests"
      sampled_requests_enabled   = false
    }
  }

  # block requests that do not have an API key. Blocking at WAF level costs $0.60/M requests, doing the same at API Gateway level costs $3.50/M requests
  rule {
    name     = "block-requests-with-no-api-key"
    priority = 5

    action {
      block {}
    }

    statement {
      not_statement {
        statement {
          size_constraint_statement {
            comparison_operator = "GT"
            size                = 0

            field_to_match {
              single_header {
                name = "x-api-key"
              }
            }

            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "block-requests-with-no-api-key"
      sampled_requests_enabled   = true
    }
  }

  #  rule {
  #    name     = "geo-ip-blacklist"
  #    priority = 10
  #
  #    action {
  #      block {
  #      }
  #    }
  #
  #    statement {
  #
  #      geo_match_statement {
  #        country_codes = [
  #          "FR",
  #        ]
  #      }
  #    }
  #
  #    visibility_config {
  #      cloudwatch_metrics_enabled = true
  #      metric_name                = "geo-ip-blacklist"
  #      sampled_requests_enabled   = true
  #    }
  #  }

  rule {
    name     = "rate-limit-external-ips"
    priority = 20

    action {
      block {}
    }

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        # per 5 minutes => 17 events / second
        limit              = 5000

        scope_down_statement {
          not_statement {
            statement {
              ip_set_reference_statement {
                arn = aws_wafv2_ip_set.phoenix_internal.arn
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-external-ips"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "protect-model-api"
    priority = 100

    action {
      block {}
    }

    statement {
      and_statement {
        statement {
          not_statement {
            statement {
              ip_set_reference_statement {
                arn = aws_wafv2_ip_set.phoenix_internal.arn
              }
            }
          }
        }
        statement {
          byte_match_statement {
            positional_constraint = "CONTAINS"
            search_string         = "/v1/model"
            field_to_match {
              uri_path {}
            }
            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "protect-model-api"
      sampled_requests_enabled   = false
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "telemetry_api"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_ip_set" "phoenix_internal_cloudfront" {
  name               = "phoenix_internal"
  description        = "Phoenix internal IP addresses"
  scope              = "CLOUDFRONT"
  ip_address_version = "IPV4"
  addresses          = [
    for cidr in concat(
      values(var.phx_vpn_cidrs),
      [for ip in var.extra_whitelisted_ips : "${split("#", ip)[1]}/32"]
    ) : cidr
  ]
}

resource "aws_wafv2_ip_set" "phoenix_internal" {
  name               = "phoenix_internal"
  description        = "Phoenix internal IP addresses"
  scope              = "REGIONAL"
  ip_address_version = "IPV4"
  addresses          = [
    for cidr in concat(
      values(var.phx_vpn_cidrs),
      [for ip in var.extra_whitelisted_ips : "${split("#", ip)[1]}/32"]
    ) : cidr
  ]
}

resource "aws_athena_database" "wafrulesdb" {
  name   = "wafrulesdb"
  bucket = aws_s3_bucket.wafrulesdb.bucket
}

resource "aws_glue_catalog_table" "wafrules" {
  name          = "wafrules"
  database_name = aws_athena_database.wafrulesdb.name

  table_type = "EXTERNAL_TABLE"

  lifecycle {
    ignore_changes = [
      # ignore changes to the columns because TF generates changes all the time without any changes
      storage_descriptor[0].columns,
    ]
  }

  partition_keys {
    name = "date"
    type = "string"
  }

  partition_keys {
    name = "hour"
    type = "int"
  }

  # Scanned 715.51 KB for 2023-03-24 14:00:00 => 2023-03-24 15:00:00
  # 480.21 KB with date filtering
  parameters = {
    "EXTERNAL"           = "TRUE"
    "has_encrypted_data" = false
    "projection.enabled" = true,

    "projection.date.type"          = "date",
    "projection.date.range"         = "2023/03/01,NOW",
    "projection.date.format"        = "yyyy/MM/dd",
    "projection.date.interval"      = 1,
    "projection.date.interval.unit" = "DAYS",

    "projection.hour.digits" = "2"
    "projection.hour.range"  = "01,24"
    "projection.hour.type"   = "integer"

    "storage.location.template" = "s3://${aws_s3_bucket.wafrulesdb.bucket}/${local.wafrulesdb_s3_prefix}/$${date}/$${hour}"
  }

  # https://docs.aws.amazon.com/athena/latest/ug/waf-logs.html#create-waf-table-partition-projection
  storage_descriptor {
    location      = "s3://${aws_s3_bucket.wafrulesdb.bucket}/${local.wafrulesdb_s3_prefix}"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.IgnoreKeyTextOutputFormat"

    ser_de_info {
      name                  = "jsonserde"
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"

      parameters = {
        "serialization.format" = "1"
      }
    }

    columns {
      name = "terminatingRuleId"
      type = "string"
    }

    columns {
      name = "httpSourceName"
      type = "string"
    }

    columns {
      name = "action"
      type = "string"
    }

    columns {
      name = "httpSourceId"
      type = "string"
    }

    columns {
      name = "terminatingRuleType"
      type = "string"
    }

    columns {
      name = "webaclId"
      type = "string"
    }

    columns {
      name = "timestamp"
      type = "float"
    }

    columns {
      name = "formatVersion"
      type = "int"
    }

    columns {
      name = "ruleGroupList"
      type = "array<struct<rulegroupid:string,terminatingrule:struct<ruleid:string,action:string,rulematchdetails:array<struct<conditiontype:string,sensitivitylevel:string,location:string,matcheddata:array<string>>>>,nonterminatingmatchingrules:array<struct<ruleid:string,action:string,rulematchdetails:array<struct<conditiontype:string,sensitivitylevel:string,location:string,matcheddata:array<string>>>>>,excludedrules:string>>"
    }

    columns {
      name = "httpRequest"
      type = "struct<headers:array<struct<name:string,value:string>>,clientIp:string,args:string,requestId:string,httpVersion:string,httpMethod:string,country:string,uri:string>"
    }

    columns {
      name = "rateBasedRuleList"
      type = "array<struct<ratebasedruleid:string,limitkey:string,maxrateallowed:int>>"
    }

    columns {
      name = "nonTerminatingMatchingRules"
      type = "array<struct<ruleid:string,action:string,rulematchdetails:array<struct<conditiontype:string,sensitivitylevel:string,location:string,matcheddata:array<string>>>,captcharesponse:struct<responsecode:string,solvetimestamp:string>>>"
    }

    columns {
      name = "terminatingRuleMatchDetails"
      type = "array<struct<conditiontype:string,sensitivitylevel:string,location:string,matcheddata:array<string>>>"
    }
  }
}


resource "aws_athena_workgroup" "wafrules" {
  name = "wafrules"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location       = "s3://${aws_s3_bucket.wafrulesdb.bucket}/athena-results/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }

    engine_version {
      selected_engine_version = "Athena engine version 3"
    }
  }
}

resource "aws_s3_bucket" "wafrulesdb" {
  bucket = "phxlabs-wafrulesdb-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
}

resource "aws_s3_bucket_lifecycle_configuration" "wafrulesdb" {
  bucket = aws_s3_bucket.wafrulesdb.id

  rule {
    id = "expire-logs-after-30-days"

    filter {
      prefix = local.wafrulesdb_s3_prefix
    }

    expiration {
      days                         = 30
      expired_object_delete_marker = false
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }

    status = "Enabled"
  }
}

resource "aws_s3_bucket_ownership_controls" "wafrulesdb" {
  bucket = aws_s3_bucket.wafrulesdb.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "wafrulesdb" {
  bucket = aws_s3_bucket.wafrulesdb.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "wafrulesdb" {
  bucket = aws_s3_bucket.wafrulesdb.id

  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "wafrulesdb" {
  bucket = aws_s3_bucket.wafrulesdb.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_kinesis_firehose_delivery_stream" "wafrulesdb" {
  name        = "aws-waf-logs-firewall-manager-central"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.wafrulesdb_firehose_role.arn
    bucket_arn = aws_s3_bucket.wafrulesdb.arn

    buffering_size     = 100
    buffering_interval = 300

    compression_format = "GZIP"

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = aws_cloudwatch_log_group.wafrulesdb.name
      log_stream_name = aws_cloudwatch_log_stream.wafrulesdb.name
    }

    prefix              = local.wafrulesdb_s3_prefix
    #    prefix              = "${var.output_prefix}/!{partitionKeyFromQuery:event_name}/!{partitionKeyFromQuery:version}/day=!{partitionKeyFromQuery:timestamp_day}/hour=!{partitionKeyFromQuery:timestamp_hour}/"
    error_output_prefix = "errors/"
  }
}

locals {
  wafrulesdb_s3_prefix = "wafrulesdb/"
}

resource "aws_cloudwatch_log_group" "wafrulesdb" {
  name              = "/aws/kinesisfirehose/wafrulesdb"
  retention_in_days = 30
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn
}

resource "aws_cloudwatch_log_stream" "wafrulesdb" {
  name           = "S3Delivery"
  log_group_name = aws_cloudwatch_log_group.wafrulesdb.name
}

resource "aws_iam_role" "telemetry_firehose_role" {
  name = "${terraform.workspace}-telemetry_firehose_role"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": "sts:AssumeRole",
      "Principal": {
        "Service": "firehose.amazonaws.com"
      },
      "Effect": "Allow",
      "Sid": ""
    }
  ]
}
EOF

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_iam_role" "wafrulesdb_firehose_role" {
  name = "wafrulesdb_firehose_role"

  assume_role_policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Action" : "sts:AssumeRole",
          "Principal" : {
            "Service" : "firehose.amazonaws.com"
          },
          "Effect" : "Allow",
          "Sid" : ""
        }
      ]
    }
  )
}

resource "aws_iam_role_policy" "wafrulesdb_firehose_role" {
  name = "wafrulesdb_firehose_role"
  role = aws_iam_role.wafrulesdb_firehose_role.id

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Sid" : "",
          "Effect" : "Allow",
          "Action" : [
            "s3:*"
          ],
          "Resource" : [
            aws_s3_bucket.wafrulesdb.arn,
            "${aws_s3_bucket.wafrulesdb.arn}/*"
          ]
        },
        {
          "Sid" : "",
          "Effect" : "Allow",
          "Action" : [
            "logs:PutLogEvents"
          ],
          "Resource" : [
            aws_cloudwatch_log_group.wafrulesdb.arn
          ]
        },
        {
          "Sid" : "",
          "Effect" : "Allow",
          "Action" : [
            "logs:PutLogEvents"
          ],
          "Resource" : [
            "*"
          ]
        },
      ]
    }
  )
}
