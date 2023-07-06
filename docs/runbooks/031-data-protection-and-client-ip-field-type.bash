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
  "hydraservices-dev dev"
  "hydraservices-dev prot"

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
  # ignore first error because of resource renaming
  game_env apply || true
  aws logs delete-log-group --log-group-name "/vpc/${ENVIRONMENT_NAME}_log_flow" || true
  aws iam delete-role --role-name "${ENVIRONMENT_NAME}_log_flow" || true
  game_env apply

  python deploy/ingest_app_integration_tests.py run-tests $API_KEY $RAW_API_ENDPOINT --source "031-data-protection-and-client-ip-field-type deployment script"
done
