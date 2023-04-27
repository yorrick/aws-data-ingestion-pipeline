#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
  "insights-dev da_1"
  "insights-dev dev"
  "bismuth-dev main"
  "infrapackman-dev main"
  "dragon-dev main"
  "falcon-dev main"
  "ember-dev main"
  "ember-prod cert"
  "ember-prod prod"
  "hydraservices-prod cert"
  "hydraservices-prod main"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials environment $environment)"

#  cd deploy/game_environment
#  terraform init --reconfigure -backend-config=bucket=arn:aws:s3:us-east-1:$ACCOUNT_ID:accesspoint/ops
#  terraform state rm aws_s3_bucket.telemetry_backup
#  terraform state rm aws_s3_bucket_ownership_controls.telemetry_backup
#  terraform state rm aws_s3_bucket_server_side_encryption_configuration.telemetry_backup
#  terraform state rm aws_s3_bucket_versioning.telemetry_backup
#  terraform state rm aws_s3_bucket_public_access_block.telemetry_backup
#  terraform state rm aws_s3_bucket_policy.telemetry_backup
#  cd ../..

  game_env apply
done
