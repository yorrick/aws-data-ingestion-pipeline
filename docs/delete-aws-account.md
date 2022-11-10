## Delete an AWS Account

See https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_accounts_close.html for official documentation.

### Steps

- In Service Catalog, go to "Provisioned Products", select the corresponding product, "Actions", and "Terminate". This action removes the account from its OU and your landing zone.
- Then, go to "AWS Organizations" service, "AWS accounts", click on account name, and click on "Close" button.
- Remove all references to the account in all permissions sets (this is not done automatically, and references to deleted account will prevent you from provisioning permissions sets to other accounts).
