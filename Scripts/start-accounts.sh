#!/bin/bash
# Keep hosted .env settings out of the local CLI's working directory.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work="$root/build/awdah-local"
umask 077
mkdir -p "$work/supabase"
for item in config.jsonc templates schemas migrations functions; do
    cp -R "supabase/$item" "$work/supabase/"
done
cd "$work"
supabase start -x realtime,storage-api,imgproxy,postgres-meta,studio,logflare,vector,supavisor >stack.log 2>&1 || {
    echo "Local Supabase failed to start. Inspect build/awdah-local/stack.log privately." >&2
    exit 1
}
supabase status --output json | python3 "$root/Scripts/local-settings.py" "$root/App/Awdah.local.xcconfig"
