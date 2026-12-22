"""Offline preflight for the AgentHub source and browser preview. Python 3.11+, Node 22+."""
import argparse
import base64
from collections import Counter
import csv
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
MAC = ROOT / "Prototypes/MacPreview"
PHONE = ROOT / "Prototypes/PhonePreview"
RESEARCH = ROOT / "Docs/Research"


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def check_matrix(evidence):
    catalogue = json.loads((RESEARCH / "matrix.json").read_text(encoding="utf-8"))
    with (RESEARCH / "matrix.csv").open(newline="", encoding="utf-8") as stream:
        rows = list(csv.DictReader(stream))
    require(rows == [{k: str(v) for k, v in row.items()} for row in catalogue], "CSV and JSON differ")
    require(len(rows) == len({r["repository"].casefold() for r in rows}) == 220, "Repository count")
    require(len({r["theme"] for r in rows}) == 9, "Theme count")
    require({row["group"] for row in catalogue} == set(range(1, 16)), "Decision references")
    require(Counter(r["status"] for r in rows) == {"Design input": 122, "P1": 42, "P2": 46, "P3": 10},
            "Review the adoption and priority counts")
    summary = (RESEARCH / "README.md").read_text(encoding="utf-8")
    backlog = (RESEARCH / "BACKLOG.md").read_text(encoding="utf-8")
    blobs = {}
    if evidence:
        # Optional, supplied separately. The source package does not contain
        # copies of the third-party projects or need network access for QA.
        blobs = {p.name: p for p in evidence.glob("*/*") if p.is_file() and not p.is_symlink()}
    for row in catalogue:
        name = row["repository"]
        key = row["blob"]
        require(all(re.fullmatch("[a-f0-9]{40}", row[k]) for k in ("commit", "blob")), name)
        base = "https://github.com/" + name + "/blob/" + row["commit"] + "/"
        require(unquote(row["source"]) == f"{base}{row['file']}#L{row['line']}", name + " permalink")
        require(row["source"] in summary and row["notice"] in summary and row["notice"].startswith(base),
                name + " missing reference")
        if row["status"] != "Design input":
            require(row["source"] in backlog, name + " missing backlog entry")
        if evidence:
            require(key in blobs, name + " missing source file")
            data = blobs[key].read_bytes()
            identity = hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False).hexdigest()
            require(identity == key, name + " source differs")
            line = data.decode("utf-8", errors="replace").splitlines()[row["line"] - 1]
            require(row["symbol"] in line, name + " symbol moved")
    print("PASS 220 projects, 9 themes, 15 decisions and 98 backlog references")
    if evidence:
        print("PASS 220 recorded source blobs and cited symbol positions")


def check_app():
    for name in ("LICENSE", "NOTICE"):
        require((ROOT / name).read_bytes() == (MAC / "Support/Licenses/KarimEldamaty" / name).read_bytes(),
                "Bundled copy differs from " + name)
    expected = {"app-sandbox", "network.client", "network.server", "files.user-selected.read-only"}
    for name, keys in [("App", expected), ("Preview", {"app-sandbox"})]:
        entitlements = plistlib.loads((MAC / f"Support/{name}.entitlements").read_bytes())
        require(entitlements == {"com.apple.security." + k: True for k in keys}, name + " entitlements")
        require(all(v is True for v in entitlements.values()), name + " entitlement types")
    project = (PHONE / "AgentHubPhone.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    info = plistlib.loads((PHONE / "AgentHubPhone/Info.plist").read_bytes())
    require({k for k in info if k.endswith("UsageDescription")} ==
            {"NSCameraUsageDescription", "NSFaceIDUsageDescription"}, "Review iOS privacy permissions")
    require("when you tap Scan" in info["NSCameraUsageDescription"], "Explain camera consent")
    require(info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is False,
            "The mobile name file requires a single scene")
    require(not any(flag in project for flag in ("LAYOUT_SCAN_FIXTURE", "PREVIEW_QA", "PracticeApp.swift")),
            "Separate test-only controls from AgentHubPhone")
    for name in ("Info", "CLI"):
        info = plistlib.loads((MAC / f"Support/{name}.plist").read_bytes())
        for setting, key in [("MARKETING_VERSION", "CFBundleShortVersionString"),
                             ("CURRENT_PROJECT_VERSION", "CFBundleVersion")]:
            values = re.findall(setting + r"\s*=\s*([^;]+);", project)
            require(len(values) >= 2 and set(values) == {info[key]}, name + " version mismatch")
    print("PASS Apple versions, entitlements, camera purpose, single-scene storage, test separation and credits")


def check_docs():
    files = list(ROOT.glob("*.md"))
    for part in ("Docs", "Prototypes", "Showcase"):
        files += [path for path in (ROOT / part).rglob("*.md")
                  if not {".build", "DerivedData", "LocalBuild", "node_modules"}.intersection(path.parts)]
    total = 0
    for path in files:
        for link in re.findall(r"\]\(([^)]+)\)", path.read_text(encoding="utf-8")):
            target = urlsplit(link)
            if target.scheme or not target.path:
                continue
            full = (path.parent / unquote(target.path)).resolve()
            require(full.is_relative_to(ROOT) and full.exists(), f"Missing local link in {path.name} – {link}")
            total += 1
    print(f"PASS {total} local Markdown file references")


class TourAssets(HTMLParser):
    def __init__(self):
        super().__init__()
        self.references = set()
        self.chapters = []

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        for field in ("src", "href", "poster"):
            if field in attributes:
                self.references.add(attributes[field])
        if tag == "button" and "data-start" in attributes:
            self.chapters.append(int(attributes["data-start"]))


def check_tour():
    tour = ROOT / "Showcase/tour"
    page = TourAssets()
    page.feed((tour / "index.html").read_text(encoding="utf-8"))
    for link in page.references:
        target = urlsplit(link)
        file = (tour / unquote(target.path)).resolve()
        require(not target.scheme and not target.netloc and file.is_relative_to(ROOT)
                and file.is_file() and file.stat().st_size, f"Missing local tour asset – {link}")
    require({"Walkthrough.mp4", "Walkthrough.vtt", "GettingStarted.pdf"} <= page.references,
            "Link the film, timed captions and guide")
    vtt = (tour / "Walkthrough.vtt").read_text(encoding="utf-8")
    def timestamp(seconds):
        return f"00:{seconds // 60:02}:{seconds % 60:02}.000"

    blocks = re.split(r"\n{2,}", vtt.strip())
    require(blocks[0] == "WEBVTT" and len(blocks) == 16, "Expected 15 timed captions")
    for number, block in enumerate(blocks[1:], 1):
        lines = block.splitlines()
        timing = f"{timestamp((number-1)*4)} --> {timestamp(number*4)}"
        require(len(lines) >= 3 and lines[:2] == [str(number), timing] and all(t.strip() for t in lines[2:]),
                f"Missing or discontinuous caption {number}")
        words = lines[2:]
        require(len(words) <= 2 and max(map(len, words)) <= 40 and len(" ".join(words)) <= 68,
                f"Caption {number} is too long for its four-second scene")
    require(page.chapters == [0, 8, 16, 28, 36, 44, 52], "Review chapters against the film")
    print("PASS local tour assets, seven chapters and 15 timed captions")


def check_site():
    with tempfile.TemporaryDirectory(prefix="AgentHub-website-") as temp:
        subprocess.run(["node", "Showcase/build.mjs", temp], cwd=ROOT, check=True, capture_output=True)
        require((ROOT / "index.html").read_bytes() == (Path(temp) / "index.html").read_bytes(),
                "Stale site. Run node Showcase/build.mjs . and check the output.")
        package = Path(temp) / "AgentHub offline"
        args = ["node", "Showcase/build.mjs", str(package), "--with-tour"]
        subprocess.run(args, cwd=ROOT, check=True, capture_output=True)
        page = (package / "index.html").read_text(encoding="utf-8")
        for name in ("index.html", "GettingStarted.pdf"):
            require(f'href="Showcase/tour/{name}"' in page, "Missing offline link to " + name)
        files = {f"Showcase/tour/{filename}" for filename in (
            "index.html", "Cover.jpg", "Walkthrough.mp4", "Walkthrough.vtt", "GettingStarted.pdf", "tour.js", "tour.css"
        )} | {"Showcase/media/agenthub.svg"}
        require({item.relative_to(package).as_posix() for item in package.rglob("*") if item.is_file()}
                == files | {"index.html"}, "Unexpected file in the offline site")
        for name in files - {"Showcase/tour/index.html"}:
            require((ROOT / name).read_bytes() == (package / name).read_bytes(), "Mismatched copy of " + name)
        player = (package / "Showcase/tour/index.html").read_text(encoding="utf-8")
        track = re.search(r'src="data:text/vtt;charset=utf-8;base64,([^"]+)"', player)
        require(track and base64.b64decode(track.group(1), validate=True)
                == (ROOT / "Showcase/tour/Walkthrough.vtt").read_bytes(), "Offline video captions do not match")
        unpacked = player.replace("media-src 'self' data:;", "media-src 'self';").replace(
            track.group(0), 'src="Walkthrough.vtt"')
        require(unpacked.strip() == (ROOT / "Showcase/tour/index.html").read_text(encoding="utf-8").strip(),
                "Check the offline tour page against the published edition")
        require(subprocess.run(args, cwd=ROOT, capture_output=True).returncode != 0,
                "A new build must leave an existing offline folder alone")
    print("PASS reproducible website, standalone gallery and complete offline tour")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--evidence", type=Path, help="Optional local source blob cache grouped by project")
    arguments = parser.parse_args()
    check_app()
    check_docs()
    check_matrix(arguments.evidence)
    check_site()
    check_tour()
