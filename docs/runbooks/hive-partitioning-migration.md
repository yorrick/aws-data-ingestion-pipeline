

## Migration procedure

- [ ] Communicate with users (for dev environments, no need to warn users in advance yet). Expected impact: NO DOWNTIME FOR INGEST API, but data may not be up to date in Athena for a couple of minutes
- [ ] Update your database credentials in Datagrip
- [ ] https://phxlabs-insights.awsapps.com/start#/ => AWSAdministratorAccess => Command line or programmatic access => Option 1 => Paste credentials in your terminal
- [ ] `./deploy/credentials.py environment <account name, eg insights-dev> <environment name, eg da_1> | source` to load desired environment's creds
- [ ] `./deploy/game_environment.py apply $ENVIRONMENT_NAME --var-file deploy/[dev|prod]-template.tfvars` to apply partitioning changes to Firehose (this will not cause downtime since Firehose partitioning will still have needed data points to perform dynamic partitioning)
- [ ] IMPACT: At this point, data seen by users may not contain the latest records
- [ ] `python deploy/game_environment/scripts/package_and_upload_and_deploy.py` to deploy lambda so model API will create tables that use Hive partitioning in the future (and events API is cleaned up)
- [ ] `./deploy/game_environment.py migrate-s3-data-for-new-partition-schema "$FIREHOSE_OUTPUT_PATH" $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME` to migrate data over to Hive partitioning, and migrate Athena tables, so they also use Hive partitioning
- [ ] END IMPACT: At this point, data seen by users is correct (since newly created models are correct, and data is migrated)
- [ ] Send ping event and check data makes its way to Athena
- [ ] Communicate with users



## Environments to update

Update environment from the least to the most sensitive.

- [ ] Insights-dev
- [ ] Insights-da_1
- [ ] Ember-dev
- [ ] Zephyr-dev


## Subsequent cleanup tasks

- [ ] Merge branch into main then prod
- [ ] Delete migrated data that used previous partitioning
