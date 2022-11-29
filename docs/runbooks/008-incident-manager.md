## Migration procedure

This is a no downtime deployment. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_account.py apply` to delete legacy SNS topic
- [ ] `./deploy/game_environment.py apply` to provision new resources
- [ ] Connect to product account, delete Chatbot channel, and "Remove workspace configuration"


## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.
