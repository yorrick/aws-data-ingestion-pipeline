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

  game_acc apply
  game_env apply

  python ingest_app_packaging/deploy.py 3aa2330254e5af65753f4fc50634e3b963eede6a

  python deploy/ingest_app_integration_tests.py run-tests $API_KEY $RAW_API_ENDPOINT --source "$script_name deployment script"
done
