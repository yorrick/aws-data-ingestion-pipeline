## Migration procedure

This is a no downtime migration. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `aws ssm delete-parameter --name /environment/$ENVIRONMENT_NAME/terraform_variables/game_name` to avoid `game_name` to be fed back to TF since it's renamed
- [ ] `./deploy/game_environment.py apply` to provision resources


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-dev
- [ ] insights-da_1
- [ ] dragon-dev
- [ ] infrapackman-dev
- [x] ember-dev
- [ ] oni-dev
- [ ] hydraservices-prod
