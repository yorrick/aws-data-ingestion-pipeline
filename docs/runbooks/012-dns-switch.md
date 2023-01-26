## Migration procedure

This is a no downtime deployment (we are not changing the DNS records, just moving corresponding resources to different TF state files).

- [ ] `credentials environment <account-name> <env-name> | source`
- [ ] `export ENVIRONMENT_ALIAS_NAME=$ENVIRONMENT_NAME` to set the alias name (for accounts that do have a single environment it makes sense that alias has the same name as the environment)
- [ ] `game_env_alias apply $ENVIRONMENT_ALIAS_NAME --var environment_name da_1 --var validate_acm_certificate true` to create TF state file in S3 BUT DO NOT APPLY COMPLETELY (ANSWER NO)
- [ ] `./deploy/game_environment_migrations.py migrate-dns-resources` to migrate TF DNS related resources from environment to alias
- [ ] `game_env_alias apply $ENVIRONMENT_ALIAS_NAME --var environment_name da_1 --var validate_acm_certificate true` to apply the rest of the changes for alias
- [ ] `game_env apply` to apply the rest of the changes for environment
 

## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.
