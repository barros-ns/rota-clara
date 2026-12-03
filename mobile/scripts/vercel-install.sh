#!/usr/bin/env bash
set -euo pipefail
sdk="${FLUTTER_HOME:-$PWD/.flutter}"
if [[ ! -x "$sdk/bin/flutter" ]]; then
  git clone --depth 1 --branch 3.41.4 https://github.com/flutter/flutter.git "$sdk"
fi
"$sdk/bin/flutter" config --no-analytics
"$sdk/bin/flutter" pub get
