#!/bin/bash
# Run the native request code against loopback only. Do not mount local secrets.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
cd build/awdah-local
export LOCAL_PUBLIC
LOCAL_PUBLIC=$(supabase status --output json | python3 -c 'import json,sys; print(json.load(sys.stdin)["PUBLISHABLE_KEY"])')
cd "$root"
files=(App/Account.swift App/MushafIndex.swift App/MurajaaPlan.swift Tests/LocalAccountChecks.swift)
if command -v swiftc >/dev/null; then
    swiftc -D DEBUG "${files[@]}" -o build/local-account-test
    build/local-account-test
else
    # Host networking is needed to reach the loopback-only test stack on Linux.
    docker run --rm --network host -e LOCAL_PUBLIC \
        -v "$root/App:/work/App:ro" -v "$root/Tests:/work/Tests:ro" \
        -w /work swift:6.2-noble bash -ec 'swiftc -D DEBUG "$@" -o /tmp/check && /tmp/check' check "${files[@]}"
fi
