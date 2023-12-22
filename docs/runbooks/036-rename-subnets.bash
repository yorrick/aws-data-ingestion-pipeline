#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
  "insights-dev dev"
  "insights-dev da_1"

  "bismuth-dev main"
  "infrapackman-dev main"
  "dragon-dev main"
  "falcon-dev main"
  "ember-dev main"
  "dauntless-dev main"
  "dauntless-dev transfer"
  "dauntless-dev tsfr"
  "hydraservices-dev dev"
  "hydraservices-dev prot"

  "ember-prod cert"
  "hydraservices-prod cert"

  "ember-prod prod"
  "hydraservices-prod main"
)

script_name=$(basename "$0")


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials environment $environment)"

  aws s3 cp s3://phxlabs-ops-$ACCOUNT_ID-us-east-1/$ENVIRONMENT_NAME/environment tmp/
  gsed -i 's/airflow_//g' tmp/environment
  aws s3 cp tmp/environment s3://phxlabs-ops-$ACCOUNT_ID-us-east-1/$ENVIRONMENT_NAME/environment

  game_env apply

  python deploy/ingest_app_integration_tests.py run-tests $API_KEY $RAW_API_ENDPOINT --source "$script_name deployment script"
done
