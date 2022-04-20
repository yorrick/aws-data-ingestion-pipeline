## Telemetry pipeline proof of concept

This will be deployed on AWS.


### Setup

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

Telemetry POC can be deployed multiple times in the same AWS account to be able to work on multiple features without creating multiple AWS accounts, 
hence we have 2 groups of terraform resources: 
 - resources that are global to AWS account (in deploy/game-account)
 - resource that are specific to a pipeline version of POC (in deploy/game-pipeline); those use terraform workspaces to handle multiple states (one per POC version)
 
Install Terraform >=1.1.7 (using [tfenv](https://github.com/tfutils/tfenv)), install AWS cli, configure your AWS credentials, then run
Terraform states are stored s3 in 
 - `s3://phxlabs-test-ops/poc/<workspace>/default.tf`
 - `s3://phxlabs-test-ops/poc/account.tf`

Please note that Macie may need to be enabled first for new AWS accounts.


In order to use Terraform, a S3 Bucket must be created first, so TF states can be stored here. The bucket is versioned.

```
export REGION=ca-central-1
export BUCKET=phxlabs-test-ops

.deploy/game-account/scripts/create_ops_bucket.sh
```


First, the account level resources must be created:

```
cd deploy/game-account
terraform init
terraform apply
```

Then, version resources can be created:

```
<choose your workspace name, must be lowercase letters, numbers, or underscore ('_')>
unset TF_WORKSPACE
cd deploy/game-pipeline
terraform workspace new phxlabs_yorrick
export TF_WORKSPACE=phxlabs_yorrick
terraform apply [--var log_level=WARNING --var lambda_reserved_concurrent_executions=500]
cd ..
```


Export useful variables for later usage

```
python deploy/game-pipeline/scripts/exports.py | source
```


Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1 minute or so for changes to be propagated.

```
aws apigateway create-deployment --rest-api-id $API_ID
```

Initiate the first deployment of lambda (a python function placeholder is used for first Terraform deployment)

```
python deploy/game-pipeline/scripts/package_and_upload.py
python deploy/game-pipeline/scripts/deploy.py
```


Create your access key for your Athena user by going [here](https://console.aws.amazon.com/iam/home#/users/<terraform-workspace>-datagrip_for_athena?section=security_credentials).

This access key can then be used as credentials from Datagrip for instance.


#### CI/CD

Github actions are responsible for testing and deploying the code if need be.
Mapping between Github branch name and game pipeline (identified by Terraform workspace name) is [here](https://github.com/PhoenixLabsCanada/hydra-telemetry-poc/blob/main/.github/workflows/ci.yml#L48)

Alternatively, you can manually package and deploy your code on any Game Pipeline with 

```
python deploy/game-pipeline/scripts/package_and_upload.py
python deploy/game-pipeline/scripts/deploy.py
```


### Tests

#### Unit tests

```
export PYTHONPATH=$PWD/src
pytest -v -s
```


#### Load tests

Install k6

```
brew install k6
```

```
k6 run --vus 200 --duration 10m -e API_KEY=$API_KEY -e HTTPS_ENDPOINT="$API_ENDPOINT/v1/events" tests/k6_load_tests.js
```


### Run in local

```
uvicorn api.main:app --reload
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
    http POST http://localhost:8000/v1/model "x-api-key:$API_KEY" @$model_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model -d @$model_name
end
```

And then send all test events under tests/events:

```fish
for event_name in tests/events/*.json
    echo $event_name
    http POST http://localhost:8000/v1/events "x-api-key:$API_KEY" @$event_name
    curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events -d @$event_name
end
```


### Monitoring

Fetch API logs with

```
awslogs get API-Gateway-Execution-Logs_$API_ID/prod ALL --timestamp --start=1m --watch
```

Fetch Lambda logs with 

```
awslogs get /aws/lambda/$TF_WORKSPACE-telemetry-poc ALL --timestamp --start=1m --watch
```
