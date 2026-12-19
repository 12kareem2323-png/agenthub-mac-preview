#!/bin/bash
# Optional, independent tool. Never installed by the Mac app.
set -euo pipefail
# shellcheck source=jobs.sh
source "$(dirname "$0")/jobs.sh"
cd "$(dirname "$0")/.."
out="${1:-$PWD/LocalBuild/Optional CLI}"
if [[ "$out" != /* ]]; then out="$PWD/$out"; fi
cli="$out/agenthub-preview"
app="$out/AgentHub Tool.app"
if [[ -e "$cli" || -L "$cli" || -e "$app" || -L "$app" ]]; then
    echo "Choose a new output folder." >&2
    exit 64
fi
work="${BUILD_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/AgentHubCLI.XXXXXXXX")}"
mkdir -p "$out" "$work"
mkdir "$app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp -R Support/Licenses "$app/Contents/Resources/"
cp Support/CLI.plist "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
    config=(--scratch-path "$work/$arch" -c release --triple "$arch-apple-macosx14.0" -j "$jobs")
    swift build "${config[@]}" --product agenthub-preview
    bin=$(swift build "${config[@]}" --show-bin-path)
    lipo "$bin/agenthub-preview" -verify_arch "$arch"
    strip -S -x -o "$work/$arch-cli" "$bin/agenthub-preview"
done
lipo -create "$work/arm64-cli" "$work/x86_64-cli" -output "$app/Contents/MacOS/agenthub-preview"
codesign --force -s - --identifier local.agenthub.karim.previewcli --options runtime --timestamp=none --entitlements Support/Preview.entitlements "$app"
ln -s "AgentHub Tool.app/Contents/MacOS/agenthub-preview" "$cli"
codesign --verify --strict --verbose=2 "$app"
lipo -archs "$cli"
codesign -d --entitlements - --xml "$app" 2>/dev/null | python3 -c 'import plistlib,sys
assert plistlib.loads(sys.stdin.buffer.read()) == {"com.apple.security.app-sandbox":True}'
python3 Scripts/test-cli.py "$cli"
