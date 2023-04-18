#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
#  "insights-dev da_1"
#  "insights-dev dev"
#  "bismuth-dev main"
#  "infrapackman-dev main"
#  "dragon-dev main"
#  "falcon-dev main"
#  "ember-dev main"
#  "ember-prod cert"
#  "ember-prod prod"
#  "hydraservices-prod cert"
  "hydraservices-prod main"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials environment $environment)"
  game_acc apply
  # ignore first error
  game_env apply || true
  # apply a second time to get around delay in permission propagation
  game_env apply
  python ingest_app_packaging/deploy.py fab4fa583eac40810cf267680b18571683dec4c6
  ./docs/send-ping-message.py 'Deployment test for 026-model-locks'
done
