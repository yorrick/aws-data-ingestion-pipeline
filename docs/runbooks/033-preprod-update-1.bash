#!/usr/bin/env bash

set -e

# This list can be fetched using "credentials account-environment-list" command
# Ordering can then be done at your discretion, ranking the less critical environments first
declare -a accounts=(
  "insights-dev 185932304500 internal"

#  "falcon-dev 789015163926 phoenix_facing"
#  "dragon-dev 787838529362 phoenix_facing"
#  "infrapackman-dev 803056304326 phoenix_facing"
#  "bismuth-dev 454559228349 phoenix_facing"

  "hydraservices-dev 091741967479 phoenix_facing"

#  "ember-dev 663016125506 phoenix_facing"

#  "hydraservices-prod 092769585707 client_facing"
#  "ember-prod 944396068684 client_facing"
)


for account in "${accounts[@]}"
do
  account_array=($account)
  ACCOUNT_NAME=${account_array[0]}
  ACCOUNT_ID=${account_array[1]}
  RESPONSE_PLAN_TYPE=${account_array[2]}

  echo "=========================== Updating account: ${ACCOUNT_NAME} (${ACCOUNT_ID}) ==========================="
  eval "$(credentials account "${ACCOUNT_NAME}")"
  game_acc apply --var response_plan_type "${RESPONSE_PLAN_TYPE}"

  # update all environments for this account
  for environment in $(credentials environment-list ${ACCOUNT_NAME})
  do
    echo "=========================== Updating environment ${ACCOUNT_NAME} ${environment} ==========================="
    eval "$(credentials environment "${ACCOUNT_NAME}" "${environment}")"
    game_env apply --var response_plan_type "${RESPONSE_PLAN_TYPE}"
    # re-deploy API Gateway
    aws apigateway create-deployment --rest-api-id $API_ID --region $ENVIRONMENT_REGION --stage-name $API_STAGE_NAME
    sleep 60
    python deploy/ingest_app_integration_tests.py run-tests $API_KEY $RAW_API_ENDPOINT --source "$(basename "$0") deployment script"
  done

  # update all aliases for this account
  IFS=$'\n' # make newlines the only separator for string splitting
  for alias_info in $(credentials environment-alias-list "${ACCOUNT_NAME}")
  do
    IFS=$' \t\n' # reset IFS
    alias_array=($alias_info)
    ALIAS_NAME=${alias_array[0]}
    ALIAS_ENVIRONMENT_TARGET=${alias_array[1]}

    echo "=========================== Updating alias ${ACCOUNT_NAME} ${ALIAS_NAME} -> ${ALIAS_ENVIRONMENT_TARGET} ==========================="
    eval "$(credentials environment-alias "${ACCOUNT_NAME}" "${ALIAS_NAME}")"
    game_env_alias apply

    # test preflight request
    http OPTIONS $API_ENDPOINT/v1/events "Origin: https://web.phxlabs.services" "Access-Control-Request-Method: GET"
    # test that CORS headers are present for POST as well
    echo -n '[{"event_name": "ping", "source": "test from shell with hydra api key", "timestamp": "'$(date -u '+%Y-%m-%d %H:%M:%S.000000')'"}]' | http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" "Origin: localhost"
  done
done
