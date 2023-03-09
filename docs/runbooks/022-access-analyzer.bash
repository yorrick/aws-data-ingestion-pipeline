#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
  "insights-dev"
  "bismuth-dev"
  "lax-dev"
  "infrapackman-dev"
  "dragon-dev"
  "falcon-dev"
  "oni-dev"
  "ember-dev"
  "ember-prod"
  "hydraservices-prod"
)


for environment in "${environments[@]}"
do
  echo "=========================== Account: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials account ${environment_array[0]})"
  game_acc apply
done
