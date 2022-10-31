## Migration procedure

This is a no downtime migration. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_environment.py apply` to create S3 event notifications, SQS queue and Lambda function
- [ ] `./deploy/game_environment_migrations.py create-glue-table-partitions $GLUE_DATABASE_NAME` to create Glue partitions for all existing data
- [ ] Update `ci.yml` file section for current environment, commit and push so Ingest app is updated (CI/CD will also send ping data to API)
- [ ] Wait until ping data from CI/CD is available in Athena


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-dev
- [x] insights-da_1
- [x] dragon-dev
- [x] infrapackman-dev
- [x] ember-dev
- [ ] oni-dev
- [ ] hydraservices-prod
