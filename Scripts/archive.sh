#!/bin/bash
# Sign locally with the account selected in Xcode. Does not upload or submit.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -s) != Darwin ]] || ! xcodebuild -version >/dev/null 2>&1; then
    echo "Run this script on the Mac with full Xcode selected." >&2
    exit 1
fi
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
if (( ${sdk%%.*} < 26 )); then
    echo "Select Xcode with the iOS 26 SDK or later." >&2
    exit 1
fi
Scripts/check-release.sh
python3 Scripts/store-packet.py
archive="$PWD/build/Awdah-$(date +%Y%m%d-%H%M%S).xcarchive"
options=(-onlyUsePackageVersionsFromResolvedFile -allowProvisioningUpdates)
if [[ -n "${BUILD_NUMBER:-}" ]]; then
    [[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo "Use a positive integer for BUILD_NUMBER." >&2; exit 1; }
    options+=("CURRENT_PROJECT_VERSION=$BUILD_NUMBER")
fi
xcodebuild -project SalatWidget.xcodeproj -scheme SalatWidget -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" \
    "${options[@]}" archive
app="$archive/Products/Applications/SalatWidget.app"
extension="$app/PlugIns/SalatWidgetExtension.appex"
for bundle in "$app" "$extension"; do
    codesign --verify --strict "$bundle"
    plutil -lint "$bundle/PrivacyInfo.xcprivacy"
    test -s "$bundle/Adhan-LICENSE.txt"
    codesign --display --entitlements - --xml "$bundle" 2>/dev/null | python3 -c 'import plistlib,sys
groups = plistlib.loads(sys.stdin.buffer.read())["com.apple.security.application-groups"]
assert "group.com.dahuum.salatwidget" in groups, "Signing profile is missing the shared App Group"'
done
for resource in Assets.car Warsh.txt ScheherazadeNew-Regular.ttf QuranASR.onnx QuranTokens.txt; do
    test -s "$app/$resource"
done
echo "Signed archive ready at $archive"
echo "Open build/AppStore/index.html for the listing and screenshots."
open -a Xcode "$archive"
