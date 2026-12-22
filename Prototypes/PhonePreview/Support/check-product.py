"""Offline checks on a built AgentHubPhone product, before installing on any device."""
import argparse
from pathlib import Path
import plistlib
import subprocess


def require(ok, message):
    if not ok:
        raise SystemExit(message)


root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("path", type=Path)
parser.add_argument("platform", choices=["iphoneos", "iphonesimulator"])
args = parser.parse_args()
app = args.path
info = plistlib.loads((app / "Info.plist").read_bytes())
source = plistlib.loads((root / "AgentHubPhone/Info.plist").read_bytes())
mac = plistlib.loads((root.parent / "MacPreview/Support/Info.plist").read_bytes())
require(info["CFBundleIdentifier"] == "com.karimeldamaty.AgentHub.CompanionPreview",
        "Expected the normal app identity")
require(info["DTPlatformName"] == args.platform and info["MinimumOSVersion"] == "17.0",
        "Unexpected platform or minimum version")
require(info["UIDeviceFamily"] == [1, 2], "Support both iPhone and iPad")
require(info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is False,
        "The on-device list has a single scene owner")
for key in ("CFBundleVersion", "CFBundleShortVersionString"):
    require(info[key] == mac[key], f"{key} differs between mobile and Mac")
purposes = {key for key in info if key.endswith("UsageDescription")}
require(purposes == {"NSFaceIDUsageDescription", "NSCameraUsageDescription"}, "Check privacy strings")
for key in purposes:
    require(source[key] == info[key], "Unexpected " + key)
require("UIBackgroundModes" not in info and "CFBundleURLTypes" not in info,
        "Review background modes or incoming URLs before shipping")

program = app / info["CFBundleExecutable"]
require(program.name == "AgentHubPhone" and program.is_file(), "Missing app")
chips = subprocess.check_output(["lipo", "-archs", str(program)], text=True).split()
if args.platform == "iphoneos":
    require(chips == ["arm64"], "Expected a device arm64 build")
images = [program] + list(app.glob("*.dylib"))
code = b"".join(image.read_bytes() for image in images)
for marker in (b"--sample-code", b"--other-code", b"PracticeScan", b"local.agenthub.layout", b"--night",
               b"LAYOUT_SCAN_FIXTURE", b"PREVIEW_QA"):
    require(marker not in code, "Found a layout-test marker in the app")
for marker in (b"CameraHost", b"com.karimeldamaty.AgentHub.local-names"):
    require(marker in code, "Missing scanner or device name store")
require(not any(app.rglob("*.xctest")), "Test bundle in app")
require(not any(app.rglob("*.gguf")) and not any(app.rglob("Names.v1")),
        "Private or large data in the app")
print("PASS", args.platform, "+".join(chips), info["CFBundleShortVersionString"],
      "build", info["CFBundleVersion"], "identity, device families, privacy descriptions, app-only code")
