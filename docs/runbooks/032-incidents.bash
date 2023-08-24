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
  # delete dependent alarms first
  aws cloudwatch delete-alarms --alarm-names "$ACCOUNT_NAME-$ENVIRONMENT_NAME-telemetry_api_422_rate"
  game_env apply
done
