#!/usr/bin/env bash

set -e

# NOTE that account names and environment names can also be dynamically fetched
declare -a environments=(
  "insights-dev dev"
  "insights-dev da_1"
  "bismuth-dev main"
  "lax-dev main"
  "infrapackman-dev main"
  "dragon-dev main"
  "falcon-dev main"
#  "oni-dev main"
  "ember-dev main"
  "ember-prod cert"
  "ember-prod prod"
  "hydraservices-prod main"
)


for environment in "${environments[@]}"
do
  echo "=========================== Environment: $environment ==========================="
  environment_array=($environment)
  eval "$(credentials environment $environment)"

  # replace spaces with underscores
  TMP_FILE_NAME=tmp/secret-value_${environment// /_}.json

  aws secretsmanager get-secret-value --secret-id /environments --query 'SecretString' | jq -r > "$TMP_FILE_NAME"

  # this will fail because the secret will only be scheduled for deletion, but not deleted yet
  # (unless account was already migrated)
  if game_acc apply ; then
    echo "Looks like game account was already migrated, skipping"
  else
      # so we force deletion
      aws secretsmanager delete-secret --secret-id /environments --force-delete-without-recovery
      # and run apply again
      game_acc apply
      # and restore the secret value
      aws secretsmanager update-secret --secret-id /environments --secret-string "file://$TMP_FILE_NAME"
  fi

  game_env apply
done
