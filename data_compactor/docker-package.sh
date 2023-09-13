#!/usr/bin/env bash

echo 'docker-package.sh running...'

set -e

mkdir -p "/app/$DIST_DIR"

cd /app/

echo "installing dependencies..."
poetry install --sync --only main
echo "dependencies installed"

VIRTUALENV_ROOT=$(poetry env info | sed -n 's/Path:\s\+\(.*virtualenvs.*\)/\1/p')
SITE_PACKAGES="$VIRTUALENV_ROOT/lib/python$PYTHON_VERSION/site-packages/"

echo $VIRTUALENV_ROOT
echo $SITE_PACKAGES

echo 'packaging files...'
cd "$SITE_PACKAGES"
ZIP_PATH="/app/$DIST_DIR/${FILE_NAME}"
rm -f "$ZIP_PATH"
zip -rq "$ZIP_PATH" .
cd /app
zip -rq "$ZIP_PATH" data_compactor
