"""Receive fixed-name app-only captures. Never accept a path from the preview."""
import re
import sys
from pathlib import Path

folder = Path(sys.argv[1])
folder.mkdir(parents=True, exist_ok=True)
header = re.compile(rb"FRAME ([A-Za-z0-9_-]+) ([0-9]+)\n")
count = 0
while line := sys.stdin.buffer.readline(256):
    match = header.fullmatch(line)
    if not match:
        raise SystemExit("Unexpected frame header")
    size = int(match[2])
    if not 0 < size < 30_000_000:
        raise SystemExit("Frame outside size bounds")
    data = sys.stdin.buffer.read(size)
    if len(data) != size or not data.startswith(b"\x89PNG\r\n\x1a\n"):
        raise SystemExit("Invalid PNG frame")
    with (folder / (match[1].decode("ascii") + ".png")).open("xb") as stream:
        stream.write(data)
    count += 1

if count < 1:
    raise SystemExit("No frames received")
print(f"Received {count} preview frames.")
