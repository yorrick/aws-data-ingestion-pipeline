#!/usr/bin/env bash

set -e

declare -a environments=(
  "insights-dev dev"
  "insights-dev da_1"
  "bismuth-dev main"
  "lax-dev main"
  "infrapackman-dev main"
  "dragon-dev main"
  "falcon-dev main"
  "oni-dev main"
  "ember-dev main"
  "ember-prod cert"
  "ember-prod prod"
  "hydraservices-prod main"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials account ${environment_array[0]})"
  game_acc apply
done
