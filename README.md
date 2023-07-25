[![ci](https://github.com/PhoenixLabsCanada/hydra-telemetry-aws-ingest/actions/workflows/ci.yml/badge.svg)](https://github.com/PhoenixLabsCanada/hydra-telemetry-aws-ingest/actions/workflows/ci.yml)


## Easy Ingest Telemetry


This repository contains
 - Ingest API application
 - Glue partition manager application
 - Ops dashboard application
 - Ingest platform provisioning

We plan to split this repository into multiple repositories in the future.

`pyproject.toml` lists dependencies for Ingest API application only, while Glue partition manager and Ops dashboard applications do not have any dependencies.


## Architecture

See the [Miro board](https://miro.com/app/board/uXjVORVd80c=/?moveToWidget=3458764548511060933&cot=10)


### Setup

Note: The setup of the project has been tested on Windows WSL v1 and MacOS.

Install [poetry](https://python-poetry.org/docs/#installation)
Optionally, you can install [httpie](https://httpie.io/docs/cli/installation) as a replacement for curl

Configure poetry and install dependencies

```
pyenv local 3.9.9  ## only if you use pyenv
poetry install
```

Activate virtual environment

```
poetry shell
export PYTHONPATH="$PWD/ingest_app_src:$PWD/glue_partition_manager:$PWD/ops_dashboard"
```


#### Shell configuration

If you are using Fish shell with Tide prompt, you can add the following to your `~/.config/fish/config.fish` file:

```
source <path-to-telemetry-poc-repo>/utils/fish-tide-prompt.fish
```

To add contextual information about the current AWS environment that looks like this:


![](docs/fish-prompt.png)



### Tests

#### Unit tests

```
pytest -v -s
```


### Code formatting

We use [black](https://black.readthedocs.io/en/stable/installation.html) to format the code.

```
black ingest_app_src ingest_app_tests ingest_app_packaging
black glue_partition_manager glue_partition_manager_packaging
black ops_dashboard ops_dashboard_packaging
```

### Code coverage

```
coverage run -m pytest -vv -s
coverage html
open htmlcov/index.html
```



#### Load tests

[This repo](https://github.com/PhoenixLabsCanada/hydra-telemetry-tools) contains all the necessary information to perform manual load tests.




### Deploy

#### Create resources 

Telemetry API can be deployed multiple times in the same AWS account to be able to work on multiple features without creating multiple AWS accounts, 
hence we have 3 groups of terraform resources: 
 - resources that are global to AWS account (in deploy/game_account)
 - resources that are specific to a environment (in deploy/game_environment); those use terraform workspaces to handle multiple states (one per environment)
 - resources that can be linked to an environment or another (in deploy/game_environment_alias); those also use terraform workspaces to handle multiple states (one per environment) 
 
Install Terraform >=1.2.9 (using [tfenv](https://github.com/tfutils/tfenv)), install AWS cli > 2.5.1 (https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html), Poetry dev dependencies, and configure your AWS credentials (`./deploy/sso.py get-account-credentials <account-name> | source`), then run
Terraform states are stored s3 in 
 - `s3://phxlabs-<$ENVIRONMENT_NAME>-ops/<workspace>/environment`
 - `s3://phxlabs-test-ops/account`

Note: Terraform version constraints is defined in `setup.tf` files.

```
export ACCOUNT_NAME=<game-name>-dev
sso get-account-credentials | source
```

Create account level resources:

```
game_acc apply [--terraform-backend-region xxx]
credentials account | source
```


Then, environment resources can be created:

```
<choose your environment name, must be lowercase letters, numbers, or underscore ('_'). It must be unique per account, and will be used as is for Terraform workspace name. If you plan to create a single environment for the account, "main" is usually the name chosen>
export ENVIRONMENT_NAME=<xxx>

game_env apply [--environment-region xxx, --var-file deploy/[dev|prod]-template.tfvars]
credentials environment | source
```

Deploy the chosen version of ingest API if needed:

```
python ingest_app_packaging/deploy.py <long-commit-hash>
```


Create one or multiple DNS records for the environment (optional):

```
export ENVIRONMENT_ALIAS_NAME=<xxx>
game_env_alias apply --var environment_name $ENVIRONMENT_NAME [--var subdomain_name <explicit-subdomain-name>]
credentials environment-alias | source
```

Update NS records in master account so that Route53 zone for environment can be used:

```
credentials master-account | source
master_acc create-ns-records
```

Re-apply with `validate_acm_certificate true` now that NS records have been created (certificate validation uses DNS and will fail otherwise).

```
credentials environment-alias <account-name> $ENVIRONMENT_ALIAS_NAME | source
game_env_alias apply --var validate_acm_certificate true
credentials environment-alias <account-name> $ENVIRONMENT_ALIAS_NAME | source
```


Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1 minute or so for changes to be propagated.

```
aws apigateway create-deployment --rest-api-id $API_ID --region $ENVIRONMENT_REGION --stage-name $API_STAGE_NAME
```

Then, (on the VPN if you're not in the office), query the model API (it should return an empty list, as no models have been registered yet)

```
http GET "$RAW_API_ENDPOINT/v1/model" "x-api-key:$API_KEY"
```

Update `ci.yml` to map new environment to a branch (a python function placeholder is used for first Terraform deployment)

Register ping model so CI/CD works

```
http POST $RAW_API_ENDPOINT/v1/model "x-api-key:$API_KEY" @ingest_app_tests/models/ping.json
```


#### Conditional creation of resources for Airflow and Redshift

Airflow and Redshift are not deployed by default, to minimize the cost of environments.
We can create those resources if needed on a environment basis, with

```
game_env apply $ENVIRONMENT_NAME --var-file=deploy/[dev|prod]-template.tfvars --var create_ecs_resources=true
```

#### Update environment / account

Once the environment is created, it can be updated with

```
game_acc apply
game_env apply
```

Optionally, you can specify variables to override their current values.


#### Get information about environment

You can know what resources have been provisioned in an environment with

```
aws ssm get-parameters-by-path --path  /environment/dev/provisioned | jq '.Parameters | map([.Name, .Value])'
```


#### Query the data with a SQL client

SQL client credentials can be fetched for all AWS accounts at once with:

```
./deploy/sso.py get-all-sql-client-profiles > ~/.aws/credentials
```

Alternatively, you can go to [AWS SSO](https://phxlabs-insights.awsapps.com/start/#/), then get credentials for "SQLClient" for the account that host the data you want to access ("Command line or programmatic access" => "Option 2: Add a profile to your AWS credentials file").

Copy those credentials (those will be valid for 12 hours) in `~/.aws/credentials`



##### Datagrip

###### Connect to Athena

 - New "Data Source" => "Other" => "AWS Athena"
 - Authentication should be set to "AWS Profile", "User" can be left empty, "Profile" is the name of the profile you just copied over to `~/.aws/credentials`.
 - Under "Schema" tab, select the schema named `<terraform-workspace>-telemetry`
 - Under "Advanced" tab, set `<terraform-workspace>-telemetry` for the "Workgroup" entry
 - "Test Connection" should now say everything works!

###### Connect to Redshift Serverless with an IAM user

This is applicable to environments where Redshift Serverless is deployed. 

 - New "Data Source" => "Other" => "Redshift"
 - Connection type should be "URL only"
 - Authentication should be set to "AWS Profile", 
 - "User" should be fetched from [SSM](https://us-east-1.console.aws.amazon.com/systems-manager/parameters/environment/main/outputs/REDSHIFT_IAM_USER_NAME) 
 - "Profile" is the name of the profile you just copied over to `~/.aws/credentials`.
 - URL can be fetched from [SSM](https://us-east-1.console.aws.amazon.com/systems-manager/parameters/environment/main/outputs/REDSHIFT_IAM_ENDPOINT)
 - You can select displayed schemas under the "Schema" tab
 - "Test Connection" should now say everything works!


### Switching environments


First, load account's credentials if needed:

```
./deploy/environment_credentials.py <account-name> <environment-name> | source
```


### Pushing a new Docker container to Ops account

Using Ops account credentials, you can push a new Docker container to the Ops account's ECR repository

```
credentials ops-account | source
PYTHON_VERSION=3.10.10-slim-bullseye
docker pull python:$PYTHON_VERSION --platform linux/amd64
docker tag python:$PYTHON_VERSION $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/python:$PYTHON_VERSION
docker push $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/python:$PYTHON_VERSION
```


### CI/CD

Github actions are used for testing and deploying the code.
Mapping between Github branch name and game environment (identified by Terraform workspace name) is [here](https://github.com/PhoenixLabsCanada/hydra-telemetry-aws-ingest/blob/main/.github/workflows/ci.yml#L48)

Alternatively, you can manually package and deploy your code on any Game Environment with 

```
python ingest_app_packaging/package_and_upload.py
python ingest_app_packaging/deploy.py
```

Terraform resources (for both account and environment levels) must be provisioned manually.


### Run in local

```
credentials environment <account-name> <environment-name> | source
uvicorn api.main:app --reload --log-config ingest_app_tests/logging_config.json
http POST http://127.0.0.1:8000/v1/events @ingest_app_tests/events/tim_bit.json
curl -H "Content-Type: application/json" -X POST http://127.0.0.1:8000/v1/events -d @ingest_app_tests/events/tim_bit.json
```


#### Event capture


Send data

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @ingest_app_tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @ingest_app_tests/events/tim_bit.json
```

Watch for changes

```
watch "aws s3 ls --rec s3://$BUCKET_NAME/events-partitioned/ | sort | tail -n 5"
```


#### Dynamic models

Try sending a tim bit:

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @ingest_app_tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @ingest_app_tests/events/tim_bit.json
```

It does not work, since tim bit model is not registered yet.

Register model:

```
http POST $API_ENDPOINT/v1/model "x-api-key:$API_KEY" @ingest_app_tests/models/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model -d @ingest_app_tests/models/tim_bit.json
```

This time, tim bit event capture will work (please wait for model cache to be invalidated)

```
http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @ingest_app_tests/events/tim_bit.json
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @ingest_app_tests/events/tim_bit.json
```


To save all models under ingest_app_tests/models you can do:

```fish
for model_name in ingest_app_tests/models/*.json
    http POST $API_ENDPOINT/v1/model "x-api-key:$API_KEY" @$model_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model -d @$model_name
end
```

And then send all test events under ingest_app_tests/events:

```fish
for event_name in ingest_app_tests/events/*.json
    echo $event_name
    http POST $API_ENDPOINT/v1/events "x-api-key:$API_KEY" @$event_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @$event_name
end
```


### Monitoring

Fetch API logs with

```
aws logs tail API-Gateway-Execution-Logs_$API_ID/prod --aws-region $ENVIRONMENT_REGION --since=1m --follow
```

Fetch Lambda logs with 

```
aws logs tail /aws/lambda/$TF_WORKSPACE-telemetry --aws-region $ENVIRONMENT_REGION --timestamp --since=1m --follow
```

### Update the dependencies

Dependabot is configured and scan the project's dependencies, for both python and Terraform deps. PRs are opened by Dependabot, that can be merged.

If you want to manually update the dependencies for Terraform or Python, read below:

#### Terraform

Terraform patches are allowed, but minor versions bump need required to update the `setup.tf` files.
Installing a new version of Terraform can be done with `tvenv`.


#### Terraform providers 

With valid AWS credentials, inside `deploy/game_account` or `deploy/game_environment`, simply run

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


### Airflow

You can fetch Airflow's logs with

```
aws logs tail airflow-$ENVIRONMENT_NAME-telemetry_airflow-[DAGProcessing|Scheduler|Task|WebServer|Worker]--since=5m --follow
```