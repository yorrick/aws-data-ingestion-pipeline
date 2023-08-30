#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
  "insights-dev da_1 internal"
  "insights-dev dev internal"
  "bismuth-dev main phoenix_facing"
  "infrapackman-dev main phoenix_facing"
  "dragon-dev main phoenix_facing"
  "falcon-dev main phoenix_facing"
  "ember-dev main phoenix_facing"
  "hydraservices-dev dev phoenix_facing"
  "hydraservices-dev prot phoenix_facing"

  "ember-prod cert client_facing"
  "ember-prod prod client_facing"

  "hydraservices-prod cert client_facing"
  "hydraservices-prod main client_facing"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)

  ACCOUNT_NAME=${environment_array[0]}
  ENVIRONMENT_NAME=${environment_array[1]}
  RESPONSE_PLAN_TYPE=${environment_array[2]}

  eval "$(credentials environment $ACCOUNT_NAME $ENVIRONMENT_NAME)"
  # delete dependent alarms first
  aws cloudwatch delete-alarms --alarm-names "$ACCOUNT_NAME-$ENVIRONMENT_NAME-telemetry_api_422_rate"
  game_env apply --var response_plan_type $RESPONSE_PLAN_TYPE
done
