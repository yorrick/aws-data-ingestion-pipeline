## Build and upload container image used for packaging

Note: please be aware that this will delete the current tag in ECR and replace it with the new one.


Load credentials from ops account:

```
credentials ops-account | source
```

In the repo root, build the image:

```
export PYTHON_VERSION=3.9
export TAG="$OPS_ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/ingest-app-packaging:$PYTHON_VERSION"
docker build --platform linux/amd64 --build-arg "PYTHON_VERSION=$PYTHON_VERSION" --tag "$TAG" ingest_app_packaging/
```

Then, using Ops account credentials, upload the image to ECR:

```

aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $OPS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com
docker push "$TAG"
```
