## Build and upload container image used for packaging

At the root of the repo, build the image:

```
export PYTHON_VERSION=3.9
export TAG="$OPS_ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/ingest-app-packaging:$PYTHON_VERSION"
docker build --platform linux/amd64 --build-arg "PYTHON_VERSION=$PYTHON_VERSION" --tag "$TAG" ingest_app_packaging/
```

Then, using Ops account credentials, upload the image to ECR:

```
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $OPS_ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com
docker push "$TAG"
```
