## Migration procedure

This is a no downtime deployment. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `for status_code in 422 500 backend_429 429; aws cloudwatch delete-alarms --alarm-names "$ACCOUNT_NAME-$ENVIRONMENT_NAME-telemetry_api_"$status_code"_rate"; end;` to delete old alarms
- [ ] `game_env apply --var telemetry_api_5xx_rate_min_sample_size 5` to provision new resources


## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.
