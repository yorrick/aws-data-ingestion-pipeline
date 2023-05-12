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
  # ignore first error because of strange Empty output error that happens only once
  game_acc apply || true
  game_acc apply

  # ignore first error because of strange Empty output error that happens only once
  game_env apply || true
  game_env apply
done
