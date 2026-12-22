#!/bin/bash
# The QA executable has a different bundle identifier and a named test-only pasteboard.
set -euo pipefail
# shellcheck source=jobs.sh
source "$(dirname "$0")/jobs.sh"
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/AgentHubQA.XXXXXXXX")"
echo "QA results will be in $work"
config=(--scratch-path "$work/build" -Xswiftc -DPREVIEW_QA -j "$jobs")
swift build "${config[@]}" --product AgentHubPreview
base=$(swift build "${config[@]}" --show-bin-path)
swift Support/Icon.swift "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$work/AppIcon.icns"
bash Scripts/bundle.sh "$base/AgentHubPreview" "$work/QA.app" "$work/AppIcon.icns" qa
for stage in device-lock account-tour account-clicks overview exercise launcher folder-batch project-names host companion local-lab; do
    "$work/QA.app/Contents/MacOS/AgentHubPreview" "--$stage" 2>"$work/$stage.log" |
        python3 Scripts/frames.py "$work/$stage"
    if grep -E 'FAILED|MISSING|NO BITMAP|NO PNG' "$work/$stage.log"; then exit 1; fi
    tail -4 "$work/$stage.log"
done
# Opt in only when checking live discovery, public signing keys, loopback
# access and an isolated random Keychain test record. No user login needed.
if [[ "${CHECK_LOGIN_ACCESS:-0}" == 1 ]]; then
    "$work/QA.app/Contents/MacOS/AgentHubPreview" --check-login-access 2>"$work/sign-in.log"
    grep '^PASS ' "$work/sign-in.log"
fi
echo "Verified captures and click checks in $work"
