#!/bin/bash
# No Apple account, provisioning changes or network access required.
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d "${TMPDIR:-/tmp}/awdah-check.XXXXXXXX")
trap 'rm -r -- "$temp"' EXIT
python3 Scripts/check-release.py
python3 Scripts/check-localizations.py
python3 Scripts/support-email.py
python3 -B Scripts/widget-cues.py
python3 -B Scripts/warsh-corpus.py
python3 -B Scripts/map-repeats.py
python3 -B Scripts/connection-map.py
python3 -B Scripts/build-letters.py
python3 -B Scripts/ayah-pairs.py
python3 -B Tests/verify-letter-index.py
swiftc -frontend -parse App/*.swift Shared/*.swift Widgets/*.swift Widgets/LockScreen/*.swift
for suite in Murajaa Reader Voice Live Backup Comparison; do
    swiftc App/{Account,WarshComparison,LetterExplorer,MushafIndex,MurajaaPlan,WarshText,VoiceFiles,RecitationTracker}.swift \
        "Tests/${suite}Checks.swift" -o "$temp/$suite"
    "$temp/$suite"
done
swiftc Shared/{PrayerModels,PrayerSettings,SharedStore,LockScreenWidgetStyle,WidgetTheme}.swift \
    Tests/WidgetStoreChecks.swift -o "$temp/WidgetStore"
"$temp/WidgetStore"
swiftc App/Support.swift Tests/SupportChecks.swift -o "$temp/Support"
"$temp/Support"
swiftc -O App/{WarshComparison,LetterExplorer,MushafIndex,WarshText,RecitationTracker,MurajaaPlan}.swift \
    Tests/LetterChecks.swift -o "$temp/Letters"
"$temp/Letters"
