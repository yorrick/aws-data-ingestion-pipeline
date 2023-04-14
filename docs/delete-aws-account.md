## Delete an AWS Account

See https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_accounts_close.html for official documentation.

### Steps

- Backup telemetry data in Ops account in `phxlabs-legacy-data-899095441857-us-east-1
`
- In master AWS account, go to Service Catalog, then "Provisioned Products", select the corresponding product, "Actions", and "Terminate". This action removes the account from its OU and your landing zone. (https://docs.aws.amazon.com/controltower/latest/userguide/unmanage-account.html)
- Remove all references to the account in all permissions sets (this is not done automatically, and references to deleted account will prevent you from provisioning permissions sets to other accounts).
- Delete game env alias resources
- Delete game env resources
- Delete game account resources
- Delete environments in Postman 
- Add account name to `IGNORED_ACCOUNT_NAMES` in `utils.py`
- Then, go to "AWS Organizations" service, "AWS accounts", click on account name, and click on "Close" button.
