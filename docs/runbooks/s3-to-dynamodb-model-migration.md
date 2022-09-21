

## Migration procedure

- [ ] Communicate with users (upgrade should take < 1m) (for dev environments, no need to warn users in advance yet)
- [ ] Update your database credentials in Datagrip
- [ ] Send a ping event with Postman and make it makes its way to Athena
- [ ] https://phxlabs-insights.awsapps.com/start#/ => AWSAdministratorAccess => Command line or programmatic access => Option 1 => Paste credentials in your terminal
- [ ] `./deploy/environment_credentials.py <account name, eg insights-dev> <environment name, eg da_1> | source` to load desired environment's creds
- [ ] `./deploy/game_environment.py apply $ENVIRONMENT_NAME --var-file deploy/dev-template.tfvars --var dynamodb_model_store=false` to create DynamoDB table / DAX cluster, and update TF output
- [ ] `./deploy/environment_credentials.py $ACCOUNT_NAME $ENVIRONMENT_NAME | source` to export new variable from TF output
- [ ] `./deploy/game_environment.py s3-to-dynamodb-model-migration s3://$BUCKET_NAME/models/ $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME` to migrate the models
- [ ] `./deploy/game_environment.py apply $ENVIRONMENT_NAME --var-file deploy/dev-template.tfvars` to make next deployed version of lambda use DynamoDB backend for models
- [ ] `python deploy/game_environment/scripts/package_and_upload_and_deploy.py <GIT_HASH> <poetry_libs_hash-telemetry_libs>` to deploy lambda (GIT_HASH should be the latest stable build of feature branch)
- [ ] Send ping event with Postman, make sure it goes to Athena
- [ ] Communicate with users


## Environments to update

Update environment from the least to the most sensitive.

- [ ] Insights-dev
- [ ] Insights-da_1
- [ ] Ember-dev
- [ ] Zephyr-dev


## Subsequent cleanup tasks

- [ ] Merge branch into main then prod
- [ ] Add monitoring on DAX
- [ ] Delete models in s3
- [ ] Delete S3ModelStore in codebase, and TF resources related to it
