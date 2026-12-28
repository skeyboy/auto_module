#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for manifest in tool/pubspec.yaml packages/*/*/pubspec.yaml; do
  dir=${manifest%/pubspec.yaml}
  if grep -q 'sdk: flutter' "$manifest"; then runner=flutter; else runner=dart; fi
  (cd "$dir" && "$runner" pub get "$@")
done
