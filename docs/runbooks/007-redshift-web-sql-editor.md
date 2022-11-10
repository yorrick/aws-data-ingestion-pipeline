## Migration procedure

This is a no downtime deployment. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_account.py apply` to provision IAM policies that are used by SSO
- [ ] `aws ssm get-parameter --name "/environment/$ENVIRONMENT_NAME/provisioned/CREATE_REDSHIFT_RESOURCES" --query 'Parameter.Value'` to check whether Redshift is provisioned in the environment. If not, no other steps are needed.
- [ ] `./deploy/game_environment.py apply --var force_redshift_processed_external_schema_recreation=true` to re-create external schema with fixed permissions
- [ ] Test connecting to Redshift using SQL editor, and run a select query on "base" table


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-dev
- [x] dragon-dev
- [x] infrapackman-dev
- [x] ember-dev 
- [x] oni-dev
- [x] hydraservices-prod


## Master account update

 - [x] `./deploy/phx_master_account.py apply` to attach new policies to SSO SQLClient role
