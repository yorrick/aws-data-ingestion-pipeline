## Telemetry pipeline proof of concept

This will be deployed on AWS.



### Deploy

Install Terraform 1.1.5, configure your AWS credentials, then run 

```
terraform -chdir=deploy init
terraform -chdir=deploy apply
```

Then, if changes were made to API, re-deploy API (terraform does not do it), using the web console or cli, and wait for 1m or so for changes to be propagated.


### Run in local

```
export STREAM_NAME=telemetry_poc
uvicorn api.main:app --reload
echo -n '[{"event_name": "person", "name": "indy", "age": 66}]' | http POST http://127.0.0.1:8000/v1/events/
```


### Test

```
echo -n '[{"event_name": "person", "name": "camille", "age": 1}, {"event_name": "animal", "name": "ben", "teeth": 5}, {"event_name": "animal", "name": "jeanne", "teeth": 2}]' | http POST https://$TF_API_ID.execute-api.us-east-1.amazonaws.com/prod/v1/events/ "x-api-key:$API_KEY"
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
