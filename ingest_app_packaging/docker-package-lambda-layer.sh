#!/usr/bin/env bash

set -e

mkdir -p "/app/$DIST_DIR"

cd /app/
poetry install --sync --only main

VIRTUALENV_ROOT=$(poetry env info | sed -n 's/Path:\s\+\(.*virtualenvs.*\)/\1/p')
SITE_PACKAGES="$VIRTUALENV_ROOT/lib/python$PYTHON_VERSION/site-packages/"

cd "$SITE_PACKAGES"
ZIP_PATH="/app/$DIST_DIR/${FILE_NAME}"
rm -f "$ZIP_PATH"
zip -r "$ZIP_PATH" .
