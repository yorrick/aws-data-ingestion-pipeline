## Telemetry pipeline proof of concept

This will be deployed on AWS.


### Setup

Note: The setup of the project has been tested on Windows WSL v1 and MacOS.

Install [poetry](https://python-poetry.org/docs/#installation)
Optionally, you can install [httpie](https://httpie.io/docs/cli/installation) as a replacement for curl

Configure poetry and install dependencies

```
poetry config virtualenvs.path --unset
poetry config virtualenvs.in-project true
poetry install
```

Activate virtual environment

```
poetry shell
```


### Deploy

#### Create resources 

Telemetry API can be deployed multiple times in the same AWS account to be able to work on multiple features without creating multiple AWS accounts, 
hence we have 2 groups of terraform resources: 
 - resources that are global to AWS account (in deploy/game_account)
 - resource that are specific to a pipeline (in deploy/game_pipeline); those use terraform workspaces to handle multiple states (one per pipeline)
 
Install Terraform >=1.1.7 (using [tfenv](https://github.com/tfutils/tfenv)), install AWS cli, configure your AWS credentials, then run
Terraform states are stored s3 in 
 - `s3://phxlabs-<$PIPELINE_NAME>-ops/<workspace>/pipeline`
 - `s3://phxlabs-test-ops/account`

Note: Terraform version constraints is defined in `setup.tf` files.

Go to AWS SSO and get `AWSAdministratorAccess` credentials, copy paste then in your shell.

```
export ACCOUNT_NAME=insights-dev
./deploy/game_account.py apply $ACCOUNT_NAME [--terraform-backend-region xxx, --var-file account.tfvars]
./deploy/game_account.py apply $ACCOUNT_NAME --exports-only | source
```


Then, pipeline resources can be created:

```
<choose your pipeline name, must be lowercase letters, numbers, or underscore ('_'). It must be unique per account, and will be used as is for Terraform workspace name>
export PIPELINE_NAME=<xxx>

./deploy/game_pipeline.py apply $PIPELINE_NAME [--pipeline-region xxx, --var-file dev.tfvars]
./deploy/switch.py <account-name> <pipeline-name> | source


./deploy/game_pipeline.py apply $PIPELINE_NAME --exports-only | source
```


Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1 minute or so for changes to be propagated.

```
aws apigateway create-deployment --rest-api-id $API_ID --region $PIPELINE_REGION --stage-name $API_STAGE_NAME
```

Initiate the first deployment of lambda (a python function placeholder is used for first Terraform deployment)

```
python deploy/game_pipeline/scripts/package_and_upload.py [package-name]
python deploy/game_pipeline/scripts/deploy.py [package-name]
```

Then, query the model API (it should return an empty list, as no models have been registered yet)

```
http GET "$API_ENDPOINT/v1/model" "x-api-key:$API_KEY"
```


Setup monitoring with Slack:
 - create AWS ChatBot configuration named `telemetry`
 - "Publish logs to Amazon CloudWatch Logs" => "All events"
 - Slack channel `insights-production-alerts` id is `C03EH1ZTBAS`
 - "Create an IAM role using a template", "AWSChatbot-role"
 - Policy templates: "Notification Permissions"
 - Channel guardrail policies: "ReadOnlyAccess"
 - SNS Topics: `$ACCOUNT_NAME-telemetry_api_alarms`
 - Go to newly created channel, "Send test message" and check message pops in Slack

[Optional] subscribe `hydra-insights-ops@phxlabs.ca` to monitoring SNS topic .



#### Query the data with a SQL client

GO to [AWS SSO](https://phxlabs-insights.awsapps.com/start/#/), then get credentials for "SQLClient" for the account that host the data you want to access ("Command line or programmatic access" => "Option 2: Add a profile to your AWS credentials file").

Copy those credentials (those will be valid for 12 hours) in `~/.aws/credentials`



##### Datagrip

 - New "Data Source" => "Other" => "AWS Athena"
 - Authentication should be set to "AWS Profile", "User" can be left empty, "Profile" is the name of the profile you just copied over to `~/.aws/credentials`.
 - Under "Schema" tab, select the schema named `<terraform-workspace>-telemetry`
 - Under "Advanced" tab, set `<terraform-workspace>-telemetry` for the "Workgroup" entry
 - "Test Connection" should now say everything works!


### Switching environments


First, switch accounts if needed:

```
./deploy/switch.py <account-name> <pipeline-name> | source
```


### CI/CD

Github actions are used for testing and deploying the code.
Mapping between Github branch name and game pipeline (identified by Terraform workspace name) is [here](https://github.com/PhoenixLabsCanada/hydra-telemetry-poc/blob/main/.github/workflows/ci.yml#L48)

Alternatively, you can manually package and deploy your code on any Game Pipeline with 

```
python deploy/game_pipeline/scripts/package_and_upload.py
python deploy/game_pipeline/scripts/deploy.py
```

Terraform resources (for both account and pipeline levels) must be provisioned manually.


### Tests

#### Unit tests

```
export PYTHONPATH=$PWD/src
pytest -v -s
```


#### Load tests

[This repo](https://github.com/PhoenixLabsCanada/hydra-telemetry-tools) contains all the necessary information to perform manual load tests.


### Run in local

```
./deploy/switch.py <account-name> <pipeline-name> | source
uvicorn api.main:app --reload --log-config tests/logging_config.json
http POST http://127.0.0.1:8000/v1/events @tests/events/tim_bit.json
curl -H "Content-Type: application/json" -X POST http://127.0.0.1:8000/v1/events -d @tests/events/tim_bit.json
```


#### Event capture


Send data

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @tests/events/tim_bit.json
```

Watch for changes

```
watch "aws s3 ls --rec s3://$BUCKET_NAME/events-partitioned/ | sort | tail -n 5"
```


#### Dynamic models

Try sending a tim bit:

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @tests/events/tim_bit.json
```

It does not work, since tim bit model is not registered yet.

Register model:

```
http POST $API_ENDPOINT/v1/model "x-api-key:$API_KEY" @tests/models/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model -d @tests/models/tim_bit.json
```

This time, tim bit event capture will work (please wait for model cache to be invalidated)

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @tests/events/tim_bit.json
```


To save all models under tests/models you can do:

```fish
for model_name in tests/models/*.json
    http POST $API_ENDPOINT/v1/model "x-api-key:$API_KEY" @$model_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model -d @$model_name
end
```

And then send all test events under tests/events:

```fish
for event_name in tests/events/*.json
    echo $event_name
    http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @$event_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @$event_name
end
```


### Monitoring

Fetch API logs with

```
awslogs get API-Gateway-Execution-Logs_$API_ID/prod ALL --aws-region $PIPELINE_REGION --timestamp --start=1m --watch
```

Fetch Lambda logs with 

```
awslogs get /aws/lambda/$TF_WORKSPACE-telemetry ALL --aws-region $PIPELINE_REGION --timestamp --start=1m --watch
```

### Update the dependencies

Dependabot is configured and scan the project's dependencies, for both python and Terraform deps. PRs are opened by Dependabot, that can be merged.

If you want to manually update the dependencies for Terraform or Python, read below:

#### Terraform

Terraform patches are allowed, but minor versions bump need required to update the `setup.tf` files.
Installing a new version of Terraform can be done with `tvenv`.


#### Terraform providers 

Inside `deploy/game_account` or `deploy/game_pipeline`, simply run

```
terraform init --upgrade
```

To upgrade provider dependencies (Terraform lock file will be updated).

#### Python dependencies

Python dependencies are managed by Poetry. For instance, to update a pytest to `7.1.1` for dev deps, run

```
poetry add pytest="==7.1.1" --dev
```

This will update `pyproject.toml`, `poetry.lock` and the virtualenv.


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
