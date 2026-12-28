#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for pkg in gx_core gx_annotations gx_runtime gx_builder gx_operations gx_legacy gx_network gx_database_tools gx_cli gx_mcp; do
  (cd "packages/$pkg" && dart pub get "$@")
done
for pkg in gx_routing gx_l10n gx_state; do
  (cd "packages/$pkg" && flutter pub get "$@")
done
