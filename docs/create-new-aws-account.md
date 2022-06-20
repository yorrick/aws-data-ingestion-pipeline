### Create new AWS accounts

Please note that 
 - we aim at adding resources in master account in Terraform someday, to automate the steps below
 - associated permissions will probably change in the future (particularly for production accounts where we'll want more restricted access than for dev accounts)

Steps:
 - In Control Tower, enroll account, using same email pattern as other accounts
 - Wait for account to be enrolled
 - Ask for an increase lambda concurrency in quotas if needed
 - in AWS SSO, assign "Admin" group "AWSAdministratorAccess" and "SQLClient" permissions
 - in AWS SSO, assign "Analysts" group "AWSPowerUserAccess" and "SQLClient" permissions
 - in AWS SSO, assign "Developers" group "AWSPowerUserAccess" and "SQLClient" permissions
 - in AWS SSO, remove access to user used to enroll account (it is redundant)
 - in AWS SSO, create a new group for Game Team, if necessary, and assign this group "AWSReadOnlyAccess" and "SQLClient" permissions
 - Invite game devs / users into AWS SSO, and attach users to group
 - Provision new pipeline by following instructions above
 - Setup CI/CD (register new GH Actions AWS credentials in GH, and update `ci.yml` file)
 - Add new environment in Postman
 - Register at Ping model for monitoring
 - Register other common models
 - Configure Datagrip or other SQL client following the instructions above
 - Add an alias to newly created account by login into the account, then go to the main page of IAM. Alias should match `phxlabs-insights-<account-name>`
