## Migration procedure

This is a no downtime deployment. 

- [ ] `credentials account <account-name> | source`
- [ ] `aws s3 sync s3://phxlabs-$ACCOUNT_NAME-ops s3://phxlabs-ops-$ACCOUNT_ID-us-east-1` to copy Terraform state files to new bucket (does not copy versions but this is ok as we don't use them)
- [ ] `game_acc apply` to update account level outputs in SSM parameter store
- [ ] `credentials environment bismuth-dev main | source`
- [ ] `game_env apply`
- [ ] `aws s3 rm --rec s3://phxlabs-$ACCOUNT_NAME-ops` to remove old TF states
 

## Environments to update

Use [Deployed app versions dashboard](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=deployed-application-versions;accountId=899095441857) to monitor which environments have been updated.


## Cleanup tasks 

 - Delete legacy ops buckets