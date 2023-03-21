resource "aws_athena_database" "telemetry" {
  name   = "${terraform.workspace}_telemetry"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "telemetry_compaction" {
  name   = "${terraform.workspace}_telemetry_compaction"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed" {
  name   = "${terraform.workspace}_processed"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed_ci_cd" {
  name   = "${terraform.workspace}_processed_ci_cd"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed_dev" {
  name   = "${terraform.workspace}_processed_dev"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_workgroup" "telemetry" {
  name        = "${terraform.workspace}-telemetry"
  description = "Workgroup for ${terraform.workspace} environment"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = var.gb_scanned_cutoff_per_query * pow(1024, 3)

    result_configuration {
      output_location       = "s3://${aws_s3_bucket.telemetry.bucket}/athena-results/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }

    engine_version {
      selected_engine_version = var.use_athena_v3 ? "Athena engine version 3" : "AUTO"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_athena_workgroup" "telemetry_data_compaction" {
  name        = "${terraform.workspace}-telemetry-data-compaction"
  description = "Workgroup for data compaction in ${terraform.workspace} environment"

  configuration {
    enforce_workgroup_configuration    = false
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = 20 * pow(1024, 3)

    result_configuration {
      output_location       = "s3://${aws_s3_bucket.telemetry.bucket}/athena-results/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }

    engine_version {
      selected_engine_version = var.use_athena_v3 ? "Athena engine version 3" : "AUTO"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

data "archive_file" "prepare_sql_query" {
  type        = "zip"
  output_path = "tmp/prepare_sql_query.zip"
  source {
    filename = "prepare_sql_query.py"
    content  = templatefile("${path.module}/templates/prepare_sql_query.tmpl.py", {})
  }
}

resource "aws_lambda_function" "prepare_sql_query" {
  function_name    = "${terraform.workspace}-prepare-sql-query"
  role             = aws_iam_role.telemetry_data_compaction_prepare_sql_query.arn
  runtime          = "python3.9"
  filename         = data.archive_file.prepare_sql_query.output_path
  source_code_hash = data.archive_file.prepare_sql_query.output_base64sha256
  handler          = "prepare_sql_query.handler"

  environment {
    variables = {
      GLUE_DATABASE_NAME = aws_athena_database.telemetry.name
      COMPACTION_GLUE_DATABASE_NAME = aws_athena_database.telemetry_compaction.name
      EVENT_COMPACTED_S3_PREFIX = local.event_compacted_s3_prefix
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  event_compacted_s3_prefix = "events-compacted"
}

resource "aws_iam_role" "telemetry_data_compaction_prepare_sql_query" {
  name               = "${terraform.workspace}-telemetry-data-compaction-prepare-sql-query"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "telemetry_data_compaction_prepare_sql_query_athena_glue_access" {
  policy_arn = aws_iam_policy.athena_glue_access.arn
  role       = aws_iam_role.telemetry_data_compaction_prepare_sql_query.name
}

resource "aws_iam_role_policy_attachment" "telemetry_data_compaction_prepare_sql_query_cloudwatch" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.telemetry_data_compaction_prepare_sql_query.name
}

resource "aws_iam_role_policy_attachment" "telemetry_data_compaction_prepare_sql_query_remove_s3_objects" {
  policy_arn = aws_iam_policy.remove_s3_objects.arn
  role       = aws_iam_role.telemetry_data_compaction_prepare_sql_query.name
}

resource "aws_iam_policy" "remove_s3_objects" {
  name = "${terraform.workspace}-telemetry-data-compaction-remove-s3-objects"
    policy = jsonencode(
      {
        "Version": "2012-10-17",
        "Statement": [
          {
            "Effect": "Allow",
            "Action": [
                "s3:DeleteObject",
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}/${local.event_compacted_s3_prefix}/*"
            ]
          }
        ]
      }
  )
}

resource "aws_sfn_state_machine" "telemetry_data_compaction" {
  name     = "${terraform.workspace}-telemetry-data-compaction"
  role_arn = aws_iam_role.telemetry_data_compaction_state_machine.arn

  definition = jsonencode(
    {
      "Comment" : "Data compaction",
      "StartAt" : "generate_query_identify_partitions",
      "States" : {
        # Prepare the query, as ExecutionParameters are not supported (https://docs.aws.amazon.com/step-functions/latest/dg/connect-athena.html)
        # TODO this could also be done by querying s3 directly, because using SQL scan the whole table
        "generate_query_identify_partitions" : {
          "Type" : "Task",
          "Resource" : aws_lambda_function.prepare_sql_query.arn,
          "Parameters": {
            "task_type": "generate_query_identify_partitions",
            "table_name.$": "$.table_name",
            "day.$": "$.day",
            "file_size_in_mb.$": "$.file_size_in_mb",
          },
          "ResultPath": "$.query",
          "Next" : "query_identify_partitions"
        },
        "query_identify_partitions" : {
          "Resource" : "arn:aws:states:::athena:startQueryExecution.sync",
          "Parameters" : {
            "QueryString.$" : "$.query",
            "WorkGroup" : aws_athena_workgroup.telemetry_data_compaction.name,
            "ResultConfiguration" : {
              "OutputLocation" : "s3://${aws_s3_bucket.telemetry.bucket}/athena-results/"
            },
          },
          "Type" : "Task",
          "Next" : "get_results_identify_partitions"
        },
        "get_results_identify_partitions" : {
          "Resource" : "arn:aws:states:::athena:getQueryResults",
          "Parameters" : {
            "QueryExecutionId.$" : "$.QueryExecution.QueryExecutionId"
          },
          "Type" : "Task",
          "Next" : "format_result_identify_partitions"
        },
        "format_result_identify_partitions" : {
          "Type" : "Task",
          "Resource" : aws_lambda_function.prepare_sql_query.arn,
          "Parameters": {
            "task_type": "format_result_identify_partitions",
            "table_name.$": "$$.Execution.Input.table_name",
            "result_set.$": "$.ResultSet",
          },
          "Next" : "data_compaction"
        },
        "data_compaction": {
          "Type": "Map",
          "Next": "Finish",
          "ItemsPath": "$.partitions",
          "Parameters": {
            "task_type": "generate_query_data_compaction_for_partition",
            # re-inject the execution input parameters (https://docs.aws.amazon.com/step-functions/latest/dg/input-output-contextobject.html)
            "table_name.$": "$$.Execution.Input.table_name",
            "partition.$": "$$.Map.Item.Value"
          },
          "Iterator": {
            "StartAt": "generate_query_data_compaction_for_partition",
            "States": {
                "generate_query_data_compaction_for_partition": {
                  "Type": "Task",
                  "Resource": aws_lambda_function.prepare_sql_query.arn,
                  "Next": "query_data_compaction_for_partition"
                  # Use ResultPath to Include the Result with the Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-append
                  "ResultPath": "$.query",
                },
                "query_data_compaction_for_partition" : {
                  "Resource" : "arn:aws:states:::athena:startQueryExecution.sync",
                  "Parameters" : {
                    "QueryString.$" : "$.query",
                    "WorkGroup" : aws_athena_workgroup.telemetry_data_compaction.name,
                    "ResultConfiguration" : {
                      "OutputLocation.$" : "$.partition.location"
                    },
                  },
                  # Use ResultPath to Include the Result with the Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-append
                  "ResultPath": "$.query_execution",
                  "Type" : "Task",
                  "Next" : "get_results_data_compaction_for_partition"
                },
                "get_results_data_compaction_for_partition" : {
                  "Resource" : "arn:aws:states:::athena:getQueryResults",
                  "Parameters" : {
                    "QueryExecutionId.$" : "$.query_execution.QueryExecution.QueryExecutionId"
                  },
                  # Discard the Result and Keep the Original Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-null
                  "ResultPath": null,
                  "Type" : "Task",
                  "Next" : "delete_metadata_files_for_partition"
                },
                "delete_metadata_files_for_partition": {
                  "Type": "Task",
                  "Resource": aws_lambda_function.prepare_sql_query.arn,
                  "Parameters": {
                    "task_type": "delete_metadata_files_for_partition",
                    "partition.$": "$.partition",
                  },
                  "Next": "generate_query_drop_existing_partition"
                  # Discard the Result and Keep the Original Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-null
                  "ResultPath": "$.result",
                },
                "generate_query_drop_existing_partition" : {
                  "Type" : "Task",
                  "Resource" : aws_lambda_function.prepare_sql_query.arn,
                  "Parameters": {
                    "task_type": "generate_query_drop_existing_partition",
                    "day.$": "$.partition.day",
                    "hour.$": "$.partition.hour",
                    "table_name.$": "$$.Execution.Input.table_name",
                  },
                  "ResultPath": "$.query",
                  "Next" : "query_drop_existing_partition"
                },
                "query_drop_existing_partition" : {
                  "Resource" : "arn:aws:states:::athena:startQueryExecution.sync",
                  "Parameters" : {
                    "QueryString.$" : "$.query",
                    "WorkGroup" : aws_athena_workgroup.telemetry_data_compaction.name,
                  },
                  "Type" : "Task",
                  # Use ResultPath to Include the Result with the Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-append
                  "ResultPath": "$.query_execution",
                  "Next" : "generate_query_create_new_partition"
                },
                "generate_query_create_new_partition": {
                  "Type": "Task",
                  "Resource": aws_lambda_function.prepare_sql_query.arn,
                  "Parameters": {
                    "task_type": "generate_query_create_new_partition",
                    "day.$": "$.partition.day",
                    "hour.$": "$.partition.hour",
                    "location.$": "$.partition.location",
                    "table_name.$": "$.table_name",
                  },
                  # Use ResultPath to Include the Result with the Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-append
                  "ResultPath": "$.query",
                  "Next": "query_create_new_partition"
                },
                "query_create_new_partition" : {
                  "Resource" : "arn:aws:states:::athena:startQueryExecution.sync",
                  "Parameters" : {
                    "QueryString.$" : "$.query",
                    "WorkGroup" : aws_athena_workgroup.telemetry_data_compaction.name,
                  },
                  "Type" : "Task",
                  # Use ResultPath to Include the Result with the Input
                  # https://docs.aws.amazon.com/step-functions/latest/dg/input-output-resultpath.html#input-output-resultpath-append
                  "ResultPath": "$.query_execution",
#                  "Next" : "TODO"
                  "End": true
                },
              }
            }
        },
        "Finish": {
          "Type": "Succeed"
        }
      }
    }
  )
}

resource "aws_iam_role" "telemetry_data_compaction_state_machine" {
  name = "${terraform.workspace}-telemetry-data-compaction-state-machine"

  assume_role_policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Action" : "sts:AssumeRole",
          "Principal" : {
            "Service" : "states.amazonaws.com"
          },
          "Effect" : "Allow",
          "Sid" : ""
        }
      ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "telemetry_data_compaction_state_machine_athena_glue_access" {
  policy_arn = aws_iam_policy.athena_glue_access.arn
  role       = aws_iam_role.telemetry_data_compaction_state_machine.name
}

resource "aws_iam_role_policy_attachment" "telemetry_data_compaction_state_machine" {
  policy_arn = aws_iam_policy.telemetry_data_compaction_state_machine.arn
  role       = aws_iam_role.telemetry_data_compaction_state_machine.name
}

resource "aws_iam_policy" "telemetry_data_compaction_state_machine" {
  name   = "${terraform.workspace}-telemetry-data-compaction"
  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Action" : [
            "athena:StartQueryExecution",
            "athena:StopQueryExecution",
            "athena:GetQueryExecution",
            "athena:GetQueryResults",
            "athena:GetWorkGroup",
            "athena:GetTable",
          ],
          "Resource" : [
            aws_athena_workgroup.telemetry_data_compaction.arn,
          ]
        },
        {
          "Effect" : "Allow",
          "Action" : "athena:ListWorkGroups",
          "Resource" : "*"
        },
        {
          "Effect" : "Allow",
          "Action" : [
            "lambda:InvokeFunction",
          ],
          "Resource" : aws_lambda_function.prepare_sql_query.arn
        }
      ]
    }

  )
}

module "log_athena_events" {
  source = "../modules/eventbridge-to-cloudwatch-logs"

  event_pattern = jsonencode({
    "source" : ["aws.athena"]
  })

  resources_name = "${terraform.workspace}-all_athena_events"
  kms_key_arn    = aws_kms_alias.cloudwatch_log_group.arn

  # 1001 or 1002 => Data error
  # https://docs.aws.amazon.com/athena/latest/ug/error-reference.html
  failure_log_filter_pattern = "{ ($.detail.currentState = \"FAILED\") && (($.detail.athenaError.errorType = 1001) || ($.detail.athenaError.errorType = 1002)) }"
  metric_namespace           = "HydraSkynet/TelemetryIngest"
  metric_name                = "AthenaDataError"
  dimensions                 = {
    Environment = "$.detail.workgroupName"
  }
}

