#!/bin/bash
# Capture the real app in disposable simulators. Never reset a personal simulator.
set -euo pipefail
app=${1:?Provide the path to the iOS Simulator Release .app}
output=${2:-build/store-screenshots}
mkdir -p "$output"
device=
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" || true
        xcrun simctl delete "$device" || true
        device=
    fi
}
trap cleanup EXIT
runtime=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys
available = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and ".iOS-" in r["identifier"]]
print(max(available, key=lambda r:tuple(map(int,r["version"].split("."))))["identifier"])')
families=(iPhone iPad)
if [[ -n "${3:-}" ]]; then families=("$3"); fi
for family in "${families[@]}"; do
    type=$(xcrun simctl list devicetypes -j | python3 -c 'import json,sys
family=sys.argv[1]
models=[d for d in json.load(sys.stdin)["devicetypes"] if d["name"].startswith(family)]
wanted="Pro Max" if family=="iPhone" else "Pro 13-inch"
print(max((d for d in models if wanted in d["name"]),key=lambda d:d["minRuntimeVersion"])["identifier"])' "$family")
    echo "Capturing $type on $runtime"
    device=$(xcrun simctl create "Awdah-$family-$$" "$type" "$runtime")
    xcrun simctl boot "$device"
    xcrun simctl bootstatus "$device"
    xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
    xcrun simctl install "$device" "$app"
    bundle=com.dahuum.salatwidget
    ready="$(xcrun simctl get_app_container "$device" "$bundle" data)/tmp/awdah-ready"
    pages=(08-Widgets 09-LockWidgets)
    if [[ "${4:-}" == account ]]; then
        pages=(00-Account ar-Today fr-Today ar-Library fr-Library 10-ReviewAlert 11-ListenerAlert ar-Widgets ar-LockWidgets)
    elif [[ "${4:-}" != true ]]; then
        pages+=(01-Today 02-Library 03-Reader 04-Map 05-Live 06-Compare 07-Letters)
    fi
    for page in "${pages[@]}"; do
        screen=${page#*-}
        echo "Launching $screen"
        language=en
        case "$page" in ar-*) language=ar ;; fr-*) language=fr ;; esac
        rm -f "$ready"
        SIMCTL_CHILD_AWDAH_CAPTURE="$screen" xcrun simctl launch --terminate-running-process "$device" "$bundle" -AppleLanguages "($language)"
        for attempt in {1..90}; do
            if [[ -f "$ready" && "$(cat "$ready")" == "$screen" ]]; then break; fi
            sleep 1
        done
        if [[ ! -f "$ready" || "$(cat "$ready")" != "$screen" ]]; then
            echo "The simulator did not finish launching $screen" >&2
            exit 1
        fi
        if [[ "$screen" == Account ]]; then
            marker="$(dirname "$ready")/awdah-check"
            for attempt in {1..90}; do
                if [[ -f "$marker" ]]; then break; fi
                sleep 1
            done
            test "$(cat "$marker")" = verified
            echo "Awdah iOS client verified the public sample row"
        fi
        sleep 6
        shot="$output/$family-$page.png"
        for attempt in {1..4}; do
            xcrun simctl io "$device" screenshot "$shot"
            if python3 "$(dirname "$0")/check-capture.py" "$shot"; then break; fi
            if [[ $attempt == 4 ]]; then exit 1; fi
            sleep 6
        done
    done
    cleanup
done
