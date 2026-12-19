#!/bin/bash
# Use the test macros bundled with the selected Apple developer tools.
set -euo pipefail
# shellcheck source=jobs.sh
source "$(dirname "$0")/jobs.sh"
cd "$(dirname "$0")/.."
root="$(xcode-select -p)"
options=()
if [[ -d "$root/usr/lib/swift/host/plugins/testing" ]]; then
    options=(-Xswiftc -plugin-path -Xswiftc "$root/usr/lib/swift/host/plugins/testing")
fi
work="${TEST_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/AgentHubTests.XXXXXXXX")}"
swift test --scratch-path "$work" -j "$jobs" ${options[@]+"${options[@]}"}
