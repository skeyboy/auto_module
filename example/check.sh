#!/bin/sh
set -eu
cd "$(dirname "$0")"
../bin/gx generate
../bin/gx doctor --check
flutter analyze --no-pub
for app in mobile desktop; do
  (cd "apps/$app" && flutter test --no-pub)
done
