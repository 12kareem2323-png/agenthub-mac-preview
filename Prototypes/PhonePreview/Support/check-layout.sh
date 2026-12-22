#!/bin/bash
# Run only the separate, synthetic companion. The UUID must be an iOS simulator.
set -euo pipefail
cd "$(dirname "$0")/../LayoutTests"
device="${1:?Supply the UUID of a dedicated iPhone or iPad simulator}"
xcrun simctl list devices available -j | python3 -c '
import json,sys
uid = sys.argv[1]
matches = [d for platform,items in json.load(sys.stdin)["devices"].items() if ".iOS-" in platform
           for d in items if d["udid"] == uid and d["isAvailable"]]
if len(matches) != 1: raise SystemExit("Choose one available iOS simulator by UUID.")
print("Testing",matches[0]["name"])
' "$device"
work="$(mktemp -d "${TMPDIR:-/tmp}/AgentHubLayout.XXXXXXXX")"
echo "Results in $work"
build="${PHONE_LAYOUT_BUILD:-$work/Build}"
config=(-scheme CompanionLayouts -project CompanionLayouts.xcodeproj
        -destination "platform=iOS Simulator,id=$device" -configuration Debug -jobs 2
        -derivedDataPath "$build" -parallel-testing-enabled NO)
if ! xcodebuild "${config[@]}" build-for-testing > "$work/build.log" 2>&1; then
    tail -60 "$work/build.log"
    exit 1
fi

# Fresh XCTest sessions keep a stuck system keyboard from delaying later
# groups. Every test must actually run and pass, including after a runner error.
failed=0
run_group() {
    local group="$1" test_id
    shift
    local dir="$work/$group"
    mkdir "$dir"
    local filter=()
    for test_id in "$@"; do
        filter+=("-only-testing:LayoutChecks/LayoutChecks/$test_id")
        echo "$test_id" >> "$work/selected"
    done
    echo "Running $group"
    if ! xcodebuild "${config[@]}" -test-timeouts-enabled YES \
        -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 300 \
        -resultBundlePath "$dir/Screens.xcresult" "${filter[@]}" test-without-building > "$dir/log" 2>&1; then
        failed=1
        grep -E 'error:|failed|TEST FAILED' "$dir/log" | tail -12 || true
    fi
    for test_id in "$@"; do
        if grep -F " $test_id]' passed" "$dir/log"; then continue; fi
        echo "Missing a pass for $test_id" >&2
        failed=1
    done
    if [[ -d "$dir/Screens.xcresult" ]]; then
        if ! xcrun xcresulttool export attachments --path "$dir/Screens.xcresult" \
            --output-path "$dir/attachments" >"$dir/attachments.log" 2>&1; then
            tail -10 "$dir/attachments.log"
            failed=1
        fi
    fi
}
run_group replies testQuickReplyProtectsTyping testTeamHandoffAndKeyboard
run_group accounts testFindAnAccountWithoutLeakingNames testRequestComposeAndCopy
run_group home testProjectHomeAcrossAccounts testLargeProjectLanding testPrivateNamesAndLandscapeHome
run_group remember testRememberNamesBetweenLaunches
run_group scan testNoCameraManualFallback testForeignCodeNeverAppears testReviewScannedNames
run_group projects testSwitchProjectAndReturnToDraft testNameQuickDraftAndFindProjects testLargeProjectForm
run_group typing testComposeLargeDark testGrowingEditorClearsToolbar
run_group inbox testLargeTypeAndLandscape testMyQueueAndDraftRecovery testNightModeAndFilters testReplyAndSwitch
sed -nE 's/^ +func (test[[:alnum:]_]+)\(.*/\1/p' LayoutChecks.swift | sort > "$work/expected"
sort "$work/selected" > "$work/actual"
diff -u "$work/expected" "$work/actual"
exit "$failed"
