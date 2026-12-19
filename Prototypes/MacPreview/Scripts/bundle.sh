#!/bin/bash
# Bundle a previously built executable. This script never replaces an existing app.
set -euo pipefail
cd "$(dirname "$0")/.."
binary="${1:?Pass the compiled executable as argument one}"
app="${2:?Pass a new absolute .app path as argument two}"
icon="${3:?Pass the generated .icns path as argument three}"
if [[ -e "$app" || -L "$app" || "$app" != /*.app ]]; then
    echo "Use an unused absolute .app path" >&2
    exit 64
fi
if [[ ! -f "$binary" || ! -f "$icon" ]]; then
    echo "Missing executable or app icon" >&2
    exit 66
fi
mkdir -p "$(dirname "$app")"
mkdir "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Support/Info.plist "$app/Contents/"
if [[ "${4:-release}" = "qa" ]]; then
    plutil -replace CFBundleIdentifier -string local.agenthub.karim.macpreview.tests "$app/Contents/Info.plist"
fi
cp "$binary" "$app/Contents/MacOS/AgentHubPreview"
chmod 755 "$app/Contents/MacOS/AgentHubPreview"
cp Support/Ridge.png Support/Samples.json ../../Registry/tools.v1.json "$app/Contents/Resources/"
cp -R Support/Licenses "$app/Contents/Resources/"
cp "$icon" "$app/Contents/Resources/AppIcon.icns"
plutil -lint "$app/Contents/Info.plist" Support/App.entitlements
codesign --force --sign - --options runtime --timestamp=none --entitlements Support/App.entitlements "$app"
codesign --verify --deep --strict --verbose=2 "$app"
