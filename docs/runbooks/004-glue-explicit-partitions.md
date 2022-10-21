## Migration procedure

This is a no downtime migration. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_environment.py apply` to create S3 event notifications, SQS queue and Lambda function
- [ ] `./deploy/game_environment_migrations.py create-glue-table-partitions $GLUE_DATABASE_NAME` to create Glue partitions for all existing data


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-dev
- [ ] insights-da_1
- [ ] dragon-dev
- [ ] ember-dev
- [ ] infrapackman-dev
- [ ] oni-dev
- [ ] hydraservices-prod
