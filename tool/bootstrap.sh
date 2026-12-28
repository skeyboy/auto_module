#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for pkg in gx_annotations gx_runtime gx_builder gx_database_tools gx_cli gx_mcp; do
  (cd "packages/$pkg" && dart pub get "$@")
done
