### Create new AWS accounts

Please note that 
 - we aim at adding resources in master account in Terraform someday, to automate the steps below
 - associated permissions will probably change in the future (particularly for production accounts where we'll want more restricted access than for dev accounts)

Steps:
#### Create the Account
 - In Control Tower => Account Factory => Create Account
   - Account email: hydra-insights-ops+`account-name`@phxlabs.ca
   - Display name: `game`-`environment`, like `oni-dev` for instance
   - Identity Center user email: your email, that will be used to create a first user on SSO (yjansen@phxlabs.ca for instance)
   - Identity Center user email user name: your name
   - Organizational unit: liveops/phoenix/client facing product, depending on the environment
 - Wait for account to be created and enrolled
 - Apply TF changes for AWS master account `./deploy/credentials.py master-account | source; and ./deploy/master_account.py apply`
 - Ask for an increase lambda concurrency in quotas if needed

#### Add associate user groups with permission sets
 - in AWS Identity Center => AWS accounts => `account-name` => "Assign users and groups", assign "Admin" group "AWSAdministratorAccess" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => "Assign users and groups", assign "Analysts" group "AWSPowerUserAccess" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => "Assign users and groups", assign "Developers" group "AWSPowerUserAccess" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => click on account name, remove access to your user that was used to create account (it is redundant)
 - in AWS Identity Center, create a new group for Game Team, if necessary, and assign this group "AWSReadOnlyAccess" permissions for the new account
 - Invite game devs / users into AWS SSO if necessary, and attach users to group

#### Some minor cleanups:
 - Add an alias to newly created account by login into the account, by going to the main page of IAM. Alias should match `phxlabs-insights-<account-name>`
 - Using a private browser window, add MFA for root user by following instructions in https://aws.amazon.com/premiumsupport/knowledge-center/control-tower-account-root-user-access/, 
 - using 1Password virtual MFA. At the same time, add credentials in 1Password, under "PHX - LiveOps" vault

#### Create a new environment for the account:
 - Provision new environment by following instructions in [README](../README.md)
 - in AWS Identity Center => AWS accounts => `account-name` => "Change Permission Sets", assign "Admin" group "SQLClient" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => "Change Permission Sets", assign "Analysts" group "SQLClient" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => "Change Permission Sets", assign "Developers" group "SQLClient" permissions
 - in AWS Identity Center => AWS accounts => `account-name` => "Change Permission Sets", assign "`Game Team`" group "SQLClient" permissions

#### Miscellaneous/Optional
 - Setup CI/CD (update `ci.yml` file, you'll only need the AWS account number, name and environment name)
 - Add new environment in Postman
 - Register common models (for client performance and so on)
 - Configure Datagrip or other SQL client following the instructions above


### Give necessary info to game devs

Things to give to game devs for onboarding:

 - They should have received an invite on AWS SSO
 - Confluence documentation to install Postman and Datagrip client: https://phxlabs.atlassian.net/wiki/spaces/PC/pages/3260973065/How+to+create+events
 - Give API_KEY and API_ENDPOINT
 - Give name of the environment and collection created in Postman


