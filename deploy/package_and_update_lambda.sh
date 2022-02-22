#!/usr/bin/env bash

#TODO create new env in build/ dir, and install only runtime deps

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$ROOT_DIR/build"
PYTHON_EXEC_PATH=`which python`
PYTHON_VERSION=3.9
VENV_DIR="`dirname $PYTHON_EXEC_PATH`/../lib/python$PYTHON_VERSION/site-packages/"

BUCKET_NAME="$RESOURCE_PREFIX-telemetry-poc"
BUCKET_PATH="artifacts"
FUNCTION_NAME="$RESOURCE_PREFIX-telemetry-poc"
GIT_HASH=`git rev-parse --verify HEAD`

cd "$VENV_DIR" && zip -r9 "$BUILD_DIR/$GIT_HASH.zip" . \
  && cd "$ROOT_DIR/src" && zip -g "$BUILD_DIR/$GIT_HASH.zip" -r .

cd $BUILD_DIR && aws s3 cp $GIT_HASH.zip "s3://$BUCKET_NAME/$BUCKET_PATH/$GIT_HASH.zip"
aws lambda update-function-code --function-name $FUNCTION_NAME --s3-bucket $BUCKET_NAME --s3-key "$BUCKET_PATH/$GIT_HASH.zip"
