#!/usr/bin/env bash

set -e

declare -a environments=(
#  "insights-dev dev"
#  "insights-dev da_1"
#  "bismuth-dev main"
#  "lax-dev main"
#  "infrapackman-dev main"
#  "dragon-dev main"
#  "falcon-dev main"
#  "oni-dev main"
#  "ember-dev main"
#  "hydraservices-prod main"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials account ${environment_array[0]})"
  aws s3 sync s3://phxlabs-$ACCOUNT_NAME-ops s3://phxlabs-ops-$ACCOUNT_ID-us-east-1
  ./deploy/game_acc apply
  eval "$(./deploy/credentials environment $environment)"
  ./deploy/game_env apply
  aws s3 rm --rec s3://phxlabs-$ACCOUNT_NAME-ops
  aws s3 ls --human-readable --rec phxlabs-ops-$ACCOUNT_ID-us-east-1
done
