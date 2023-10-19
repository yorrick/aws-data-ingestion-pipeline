#!/usr/bin/env bash

set -e

# NOTE: packaging a lambda layer is different than packaging a lambda function
# https://docs.aws.amazon.com/lambda/latest/dg/configuration-layers.html
# Libs have to be under "python/lib/python3.x/site-packages"

# cleanup
ZIP_PATH="/app/$DIST_DIR/${FILE_NAME}"
rm -rf "/app/$DIST_DIR/*"
rm -f "$ZIP_PATH"
TARGET_LIBS_PATH="/app/$DIST_DIR/python/lib/python$PYTHON_VERSION/"
mkdir -p "$TARGET_LIBS_PATH"

# install runtime dependencies
cd /app/
# configure poetry to be able to install from private repo
poetry config http-basic.liveops $POETRY_HTTP_BASIC_LIVEOPS_USERNAME $POETRY_HTTP_BASIC_LIVEOPS_PASSWORD
poetry install --sync --only main

# zip the dependencies
VIRTUALENV_ROOT=$(poetry env info | sed -n 's/Path:\s\+\(.*virtualenvs.*\)/\1/p')
SITE_PACKAGES="$VIRTUALENV_ROOT/lib/python$PYTHON_VERSION/site-packages/"

cd "/app/$DIST_DIR/"
cp -r "$SITE_PACKAGES" "$TARGET_LIBS_PATH"
zip -r9 "$ZIP_PATH" "python/"
