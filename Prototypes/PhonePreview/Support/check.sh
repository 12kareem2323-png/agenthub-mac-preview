#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
project=AgentHubPhone.xcodeproj
plutil -lint AgentHubPhone/Info.plist "$project/project.pbxproj"
sdk=()
if path=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null); then
    sdk=(-sdk "$path" -target arm64-apple-ios17.0)
fi
xcrun swiftc -frontend -parse ${sdk[@]+"${sdk[@]}"} AgentHubPhone/AgentHubPhone.swift ../MacPreview/Sources/MobileUI/*.swift ../MacPreview/Sources/RequestCore/*.swift
python3 - <<'PY'
import json, plistlib, subprocess, struct
from pathlib import Path
import xml.etree.ElementTree as ET
project = Path("AgentHubPhone.xcodeproj")
scheme = ET.parse(project / "xcshareddata/xcschemes/AgentHubPhone.xcscheme")
data = json.loads(subprocess.check_output(["plutil","-convert","json","-o","-",str(project/"project.pbxproj")]))
o = data["objects"]
tid, = o[data["rootObject"]]["targets"]
t = o[tid]
assert t["name"] == "AgentHubPhone"
assert scheme.find(".//LaunchAction/BuildableProductRunnable/BuildableReference").attrib["BlueprintIdentifier"] == tid
info = plistlib.loads(Path("AgentHubPhone/Info.plist").read_bytes())
assert "Unlock" in info["NSFaceIDUsageDescription"]
assert "when you tap Scan" in info["NSCameraUsageDescription"]
assert {key for key in info if key.endswith("UsageDescription")} == {"NSCameraUsageDescription", "NSFaceIDUsageDescription"}
assert "UIBackgroundModes" not in info
assert info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is False
for cfg in o[t["buildConfigurationList"]]["buildConfigurations"]:
    settings = o[cfg]["buildSettings"]
    assert settings["IPHONEOS_DEPLOYMENT_TARGET"] == "17.0"
    assert settings["TARGETED_DEVICE_FAMILY"] == "1,2"
    assert settings["MARKETING_VERSION"] == "0.6.0" and str(settings["CURRENT_PROJECT_VERSION"]) == "7"
    assert settings["ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME"] == "AccentColor"
    assert "PREVIEW_QA" not in repr(data) and "LAYOUT_SCAN_FIXTURE" not in repr(data)
    assert "CODE_SIGN_ENTITLEMENTS" not in settings
files = {}
def resolve(group, base):
    for key in o[group].get("children", []):
        item = o[key]
        if item.get("sourceTree") not in ("<group>", "SOURCE_ROOT"): continue
        path = base / item.get("path", "")
        if item["isa"] == "PBXGroup": resolve(key,path)
        else: files[key]=path
resolve(o[data["rootObject"]]["mainGroup"],Path("."))
def sources(kind):
    phase, = [o[p] for p in t["buildPhases"] if o[p]["isa"] == kind]
    return {files[o[key]["fileRef"]] for key in phase["files"]}
expected = {*Path("../MacPreview/Sources/MobileUI").glob("*.swift"), Path("AgentHubPhone/AgentHubPhone.swift"), *Path("../MacPreview/Sources/RequestCore").glob("*.swift")}
assert {p.resolve() for p in sources("PBXSourcesBuildPhase")} == {p.resolve() for p in expected}
res = sources("PBXResourcesBuildPhase")
assert res == {Path("AgentHubPhone/Assets.xcassets"), Path("../MacPreview/Support/Licenses"), Path("../MacPreview/Support/Ridge.png")}
assert all(x.exists() for x in res | expected)
assert Path("AgentHubPhone/Assets.xcassets/AccentColor.colorset/Contents.json").is_file()
icon = Path("AgentHubPhone/Assets.xcassets/AppIcon.appiconset")
png = (icon / json.loads((icon/"Contents.json").read_text())["images"][0]["filename"]).read_bytes()
assert struct.unpack(">II", png[16:24]) == (1024, 1024) and png[25] == 2
print("PASS",len(expected),"Swift files, app target, shared scheme, local notices, landscape artwork, accent, RGB icon, device types and Face ID and camera descriptions")
PY
if xcrun --sdk iphonesimulator --show-sdk-path >/dev/null 2>&1; then
    work="${PHONE_BUILD_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/AgentHubPhone.XXXXXXXX")}"
    xcodebuild -jobs 2 -project "$project" -scheme AgentHubPhone -configuration Debug \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work" CODE_SIGNING_ALLOWED=NO build
    app="$work/Build/Products/Debug-iphonesimulator/AgentHubPhone.app"
    xcrun swift Support/CheckArtwork.swift ../MacPreview/Support/Ridge.png "$app/Ridge.png"
    diff -qr ../MacPreview/Support/Licenses "$app/Licenses"
    test -x "$app/AgentHubPhone"
    python3 Support/check-product.py "$app" iphonesimulator
    echo "PASS Simulator app, matching artwork and notices"
else
    echo 'SKIP iOS build. Full Xcode and the iOS Simulator SDK are required.'
fi
