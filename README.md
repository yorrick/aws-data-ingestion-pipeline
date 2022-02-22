## Telemetry pipeline proof of concept

This will be deployed on AWS.


### Setup

Create virtualenv, install [pipenv](https://pipenv.pypa.io/en/latest/), then install deps

```
pipenv install --dev
```


### Deploy

Install Terraform 1.1.5 (using [tfenv](https://github.com/tfutils/tfenv)), configure your AWS credentials, then run 

```
terraform -chdir=deploy init
terraform -chdir=deploy apply
```

Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1m or so for changes to be propagated.

### Tests

```
export PYTHONPATH=$PWD/src
pytest -v -s
```


### Run in local

```
export STREAM_NAME=telemetry_poc
uvicorn api.main:app --reload
echo -n '[{"event_name": "person", "name": "indy", "age": 66}]' | http POST http://127.0.0.1:8000/v1/events/
```


#### Event capture

```
echo -n '[{"event_name": "person", "name": "camille", "age": 1}, {"event_name": "animal", "name": "ben", "teeth": 5}, {"event_name": "animal", "name": "jeanne", "teeth": 2}]' | http POST https://$TF_API_ID.execute-api.us-east-1.amazonaws.com/prod/v1/events/ "x-api-key:$API_KEY"
```

#### Dynamic models

Try sending a tim bit:

```
echo -n '[{"event_name": "tim_bit", "size": 12.56}]' | http POST http://127.0.0.1:8000/v1/events/
```

It does not work, since tim bit model is not registered yet.

Register model:

```
echo -n '{ "title": "TimBit", "type": "object", "properties": { "event_name": { "title": "Event Name", "default": "tim_bit", "enum": [ "tim_bit" ], "type": "string" }, "size": { "title": "Size", "type": "float" } }, "required": [ "size" ], "additionalProperties": false }' | http POST http://127.0.0.1:8000/v1/model/
```

This time, tim bit event capture will work

```
echo -n '[{"event_name": "tim_bit", "size": 12.56}]' | http POST http://127.0.0.1:8000/v1/events/
```

### Monitoring

Fetch API logs with

```
awslogs get API-Gateway-Execution-Logs_rw7rki8ki8/prod ALL --timestamp --start=1m --watch
```

Fetch Lambda logs with 

```
awslogs get /aws/lambda/telemetry-poc ALL --timestamp --start=1m --watch
```
