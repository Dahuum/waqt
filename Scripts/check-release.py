"""Check release inputs on macOS or Linux with the Python standard library."""
import hashlib
import json
import plistlib
import re
import struct
from pathlib import Path

root = Path(__file__).resolve().parents[1]
project = (root / "SalatWidget.xcodeproj/project.pbxproj").read_text()
resources = root / "Resources"
icon = resources / "Assets.xcassets/AppIcon.appiconset"
image, = json.loads((icon / "Contents.json").read_text())["images"]
png = (icon / image["filename"]).read_bytes()
assert png.startswith(b"\x89PNG\r\n\x1a\n") and struct.unpack(">IIBB", png[16:26]) == (1024, 1024, 8, 2), "Use an opaque RGB 1024px icon"
assert b"tRNS" not in png, "Remove icon transparency"
for file, digest in {
    "QuranASR.onnx": "58de6db034bb4f6516b3bc1c68e7a0ac4e77abffe603a550ee87b39dcd0c7ac6",
    "QuranTokens.txt": "75b53814499cee84a07c7b7a318524d30bcaf84273c0f8b28a04176023e8c74f",
    "Warsh.txt": "5bb6abce9405303381503d469e0acb34a0ca9ff80789799d21adc51972d877f3",
    "ScheherazadeNew-Regular.ttf": "794bac8dc9e83d1d620bc471ea694f5f31d0965ce8006490a79dfc51a2d283b3",
}.items():
    assert hashlib.sha256((resources / file).read_bytes()).hexdigest() == digest, file
    assert file + " in Resources" in project, file
for key in ["CURRENT_PROJECT_VERSION", "MARKETING_VERSION", "DEVELOPMENT_TEAM"]:
    values = re.findall(r"\b" + key + r" = (.+?);", project)
    assert len(values) == 4 and len(set(values)) == 1, key + " mismatch"
group = "group.com.dahuum.salatwidget"
assert group in (root / "Shared/SharedStore.swift").read_text()
for target in ["App", "Widgets"]:
    folder = root / target
    entitlements, = folder.glob("*.entitlements")
    assert plistlib.loads(entitlements.read_bytes())["com.apple.security.application-groups"] == [group]
    info = plistlib.loads((folder / "Info.plist").read_bytes())
    assert info["CFBundleVersion"] == "$(CURRENT_PROJECT_VERSION)"
    assert info["CFBundleShortVersionString"] == "$(MARKETING_VERSION)"
    privacy = plistlib.loads((folder / "PrivacyInfo.xcprivacy").read_bytes())
    assert privacy["NSPrivacyTracking"] is False and not privacy["NSPrivacyTrackingDomains"]
    reasons = {item["NSPrivacyAccessedAPIType"]: item["NSPrivacyAccessedAPITypeReasons"]
               for item in privacy["NSPrivacyAccessedAPITypes"]}
    assert set(reasons["NSPrivacyAccessedAPICategoryUserDefaults"]) == {"CA92.1", "1C8F.1"}
    if target == "App":
        assert "C617.1" in reasons["NSPrivacyAccessedAPICategoryFileTimestamp"]
        assert info["NSMicrophoneUsageDescription"] and info["NSLocationWhenInUseUsageDescription"]
        assert "salatwidget" in info["CFBundleURLTypes"][0]["CFBundleURLSchemes"]
for field, limit in {"whats_new": 4000, "name": 30, "subtitle": 30, "description": 4000, "promotional_text": 170, "keywords": 100}.items():
    for language in ("en-US", "ar-SA"):
        value = (root / f"AppStore/{language}/{field}.txt").read_text().strip()
        assert 0 < len(value.encode() if field == "keywords" else value) <= limit, field
print("Passed icon, model, Quran, font, versions, App Group, privacy and listing checks.")
