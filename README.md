## Telemetry pipeline proof of concept

This will be deployed on AWS.


### Setup

Install poetry

```
brew install poetry
```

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

Install Terraform >=1.1.7 (using [tfenv](https://github.com/tfutils/tfenv)), configure your AWS credentials, then run
State is stored s3 in `s3://phxlabs-test-ops/poc/<workspace>/default.tf`.

Please note that Macie may need to be enabled first for new AWS accounts.

```
<choose your workspace name, must be lowercase letters, numbers, or underscore ('_')>
unset TF_WORKSPACE
cd deploy
terraform init -backend-config="key=default"
terraform workspace new phxlabs_yorrick
export TF_WORKSPACE=phxlabs_yorrick
cd ..
terraform -chdir=deploy apply
```


Export useful variables for later usage

```bash
export REGION=`terraform -chdir=deploy output -raw region`
export API_ID=`terraform -chdir=deploy output -raw api_id`
export API_KEY=`terraform -chdir=deploy output -raw api_key`
export BUCKET_NAME=`terraform -chdir=deploy output -raw bucket_name`
export FIREHOSE_STREAM_NAME=`terraform -chdir=deploy output -raw firehose_stream_name`
export GLUE_DATABASE_NAME=`terraform -chdir=deploy output -raw glue_database_name`
export FIREHOSE_OUTPUT_PATH=`terraform -chdir=deploy output -raw firehose_output_path`
```

```fish
export REGION=(terraform -chdir=deploy output -raw region)
export API_ID=(terraform -chdir=deploy output -raw api_id)
export API_KEY=(terraform -chdir=deploy output -raw api_key)
export BUCKET_NAME=(terraform -chdir=deploy output -raw bucket_name)
export FIREHOSE_STREAM_NAME=(terraform -chdir=deploy output -raw firehose_stream_name)
export GLUE_DATABASE_NAME=(terraform -chdir=deploy output -raw glue_database_name)
export FIREHOSE_OUTPUT_PATH=(terraform -chdir=deploy output -raw firehose_output_path)
```


Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1 minute or so for changes to be propagated.

```
aws apigateway create-deployment --rest-api-id $API_ID
```

Initiate the first deployment of lambda (a python function placeholder is used for first Terraform deployment)

```
python deploy/scripts/package.py
python deploy/scripts/deploy.py
```

#### CI/CD

Github actions are responsible for testing and deploying the code.

Alternatively, you can manually package and deploy your code with 

```
python deploy/scripts/package.py
python deploy/scripts/deploy.py
```


### Tests

```
export PYTHONPATH=$PWD/src
pytest -v -s
```


### Run in local

```
uvicorn api.main:app --reload
echo -n '[{"event_name": "person", "name": "indy", "age": 66}]' | http POST http://127.0.0.1:8000/v1/events/
```


#### Event capture


Send data

```
echo -n '[{"event_name": "person", "name": "camille", "age": 1}, {"event_name": "animal", "name": "ben", "teeth": 5}, {"event_name": "animal", "name": "jeanne", "teeth": 2}]' | http POST https://$API_ID.execute-api.$REGION.amazonaws.com/prod/v1/events/ "x-api-key:$API_KEY"
```

Watch for changes

```
watch "aws s3 ls --rec s3://$BUCKET_NAME/events-partitioned/ | sort | tail -n 5"
```


#### Dynamic models

Try sending a tim bit:

```
echo -n '[{"event_name": "tim_bit", "size": 12.56}]' | http POST https://$API_ID.execute-api.$REGION.amazonaws.com/prod/v1/events/ "x-api-key:$API_KEY"
```

It does not work, since tim bit model is not registered yet.

Register model:

```
echo -n '{ "title": "TimBit", "type": "object", "properties": { "event_name": { "title": "Event Name", "default": "tim_bit", "type": "string" }, "size": { "title": "Size", "type": "float" }, "name": {"title": "Name", "description": "name of timbit", "pii": true, "type": "string"} }, "required": [ "name", "size" ], "additionalProperties": false }' | http POST https://$API_ID.execute-api.$REGION.amazonaws.com/prod/v1/model/ "x-api-key:$API_KEY"
```

This time, tim bit event capture will work

```
echo -n '[{"event_name": "tim_bit", "size": 12.56, "name": "green tim"}]' | http POST https://$API_ID.execute-api.$REGION.amazonaws.com/prod/v1/events/ "x-api-key:$API_KEY"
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
