#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the path to AgentHub Preview.app}"
program="$app/Contents/MacOS/AgentHubPreview"
for target in arm64 x86_64; do lipo "$program" -verify_arch "$target"; done
lipo -archs "$program"
codesign --verify --deep --strict --verbose=2 "$app"
diff -qr Support/Licenses "$app/Contents/Resources/Licenses"
cmp Support/Info.plist "$app/Contents/Info.plist"
cmp Support/Ridge.png "$app/Contents/Resources/Ridge.png"
cmp Support/Samples.json "$app/Contents/Resources/Samples.json"
cmp ../../Registry/tools.v1.json "$app/Contents/Resources/tools.v1.json"
for arch in arm64 x86_64; do
    codesign -dv --arch "$arch" --verbose=4 "$app" 2>&1 | grep -E 'flags=.*[(,]runtime[),]'
    otool -arch "$arch" -l "$program" | awk '/minos/ {print $0; if ($2 == "14.0" || $2 == "14.0.0") good=1} END{exit !good}'
    codesign -d --arch "$arch" --entitlements - --xml "$app" 2>/dev/null |
        python3 -c 'import sys, plistlib
values=plistlib.loads(sys.stdin.buffer.read())
expected={"com.apple.security."+k: True for k in ("app-sandbox", "network.client", "network.server", "files.user-selected.read-only")}
if values!=expected or not all(x is True for x in values.values()):
    raise SystemExit("Unexpected entitlements")
print("App Sandbox + read-only model picker, network client and sign-in listener")'
    otool -arch "$arch" -L "$program" | awk 'NR>1 && $1 !~ /^\/(usr\/lib|System\/Library)\// {print "Unexpected library", $1;bad=1} END{exit bad}'
done
