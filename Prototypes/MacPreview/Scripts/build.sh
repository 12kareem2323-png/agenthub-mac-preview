#!/bin/bash
set -euo pipefail
# shellcheck source=jobs.sh
source "$(dirname "$0")/jobs.sh"
cd "$(dirname "$0")/.."
output="${1:-$PWD/LocalBuild}"
if [[ "$output" != /* ]]; then output="$PWD/$output"; fi
app="$output/AgentHub Preview.app"
if [[ -e "$app" || -L "$app" ]]; then
    echo "Use a new output directory to keep the existing app." >&2
    exit 64
fi
work="${BUILD_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/AgentHub.XXXXXXXX")}"
mkdir -p "$output" "$work"
echo "Build intermediates are in $work"
for arch in arm64 x86_64; do
    config=(--scratch-path "$work/$arch" -c release --triple "$arch-apple-macosx14.0" -j "$jobs")
    swift build "${config[@]}" --product AgentHubPreview
    base=$(swift build "${config[@]}" --show-bin-path)
    lipo "$base/AgentHubPreview" -verify_arch "$arch"
    # Strip debug symbols from a new staged executable before signing.
    strip -S -x -o "$work/$arch-bin" "$base/AgentHubPreview"
done
lipo -create "$work/arm64-bin" "$work/x86_64-bin" -output "$work/AgentHubPreview"
for target in arm64 x86_64; do lipo "$work/AgentHubPreview" -verify_arch "$target"; done
art=$(mktemp -d "$work/artwork.XXXXXXXX")
swift Support/Icon.swift "$art/AppIcon.iconset"
iconutil -c icns "$art/AppIcon.iconset" -o "$art/AppIcon.icns"
bash Scripts/bundle.sh "$work/AgentHubPreview" "$app" "$art/AppIcon.icns"
bash Scripts/verify.sh "$app"
printf '%s\n' "Built $app"
