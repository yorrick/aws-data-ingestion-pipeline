## Build and upload container image used for packaging

Copy / paste admin Ops account credentials (you get them from SSO).

Then, `data_compactor_packaging`, build the image:

```bash
export PYTHON_VERSION=3.10
export TAG="$OPS_ACCOUNT_ID.dkr.ecr.$AWS_DEFAULT_REGION.amazonaws.com/hydra-telemetry-aws-ingest-data_compactor:$PYTHON_VERSION"

# it's worth checking that the tag is correct.
echo $TAG   # "899095441857.dkr.ecr.us-east-1.amazonaws.com/hydra-telemetry-aws-ingest-data_compactor:3.10"

# wsl might require a `sudo` for these docker commands:
docker build --platform linux/amd64 --build-arg PYTHON_VERSION=$PYTHON_VERSION --tag "$TAG" .
```

Then, using Ops account credentials, upload the image to ECR:

```bash
aws ecr get-login-password --region $AWS_DEFAULT_REGION | docker login --username AWS --password-stdin $OPS_ACCOUNT_ID.dkr.ecr.$AWS_DEFAULT_REGION.amazonaws.com
docker push "$TAG"
```


## Package and deploy data compactor lambda

```bash
python utils.py package
python utils.py upload
python utils.py deploy
```
