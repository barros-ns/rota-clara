#!/usr/bin/env bash
set -euo pipefail
: "${SUPABASE_URL:?Configure SUPABASE_URL}"
: "${SUPABASE_PUBLISHABLE_KEY:?Configure SUPABASE_PUBLISHABLE_KEY}"
node "$(dirname "${BASH_SOURCE[0]}")/check-supabase-client-key.mjs"
sdk="${FLUTTER_HOME:-$PWD/.flutter}"
"$sdk/bin/flutter" build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"
