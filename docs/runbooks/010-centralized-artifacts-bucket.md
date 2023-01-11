## Migration procedure

This is a no downtime deployment. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `game_acc apply` to update GH actions role with new permissions to access centralized artifacts bucket in Ops account
- [ ] `game_env apply` to provision SSM parameter for product environments
- [ ] `./deploy/game_environment_migrations.py delete-all-lambda-layers '*telemetry_libs'` to cleanup legacy Lambda layers


## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.


## Cleanup tasks 

 - Delete artifacts bucket in each product account (delete the two `us-east-1_telemetry_artifacts` and `ca-central-1_telemetry_artifacts` resources in deploy/game_account/s3.tf), then `game_env apply`
 - Delete legacy Lambda layer versions