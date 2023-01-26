## Migration procedure

This is a no downtime deployment (we are not changing the DNS records, just moving corresponding resources to different TF state files).

- [ ] `credentials environment <account-name> <env-name> | source`
- [ ] `game_acc apply` to create TF state outputs for account
- [ ] `export ENVIRONMENT_ALIAS_NAME=$ENVIRONMENT_NAME` to set the alias name (for accounts that do have a single environment it makes sense that alias has the same name as the environment)
- [ ] `game_env_alias apply $ENVIRONMENT_ALIAS_NAME --var environment_name $ENVIRONMENT_NAME --var validate_acm_certificate true` Command will fail but TF state will be created and that's what we need
- [ ] `./deploy/game_environment_migrations.py migrate-dns-resources` to migrate TF DNS related resources from environment to alias
- [ ] `game_env apply` to apply the rest of the changes for environment
- [ ] `credentials environment-alias $ACCOUNT_NAME $ENVIRONMENT_ALIAS_NAME | source`
- [ ] `game_env_alias apply $ENVIRONMENT_ALIAS_NAME --var environment_name $ENVIRONMENT_NAME --var validate_acm_certificate true` to apply the rest of the changes for alias
 

## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.
