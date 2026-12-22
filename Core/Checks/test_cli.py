#!/usr/bin/env python3
"""Exercise the standalone offline contract with invented inputs in a fresh working directory."""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

cli = pathlib.Path(sys.argv[1]).resolve(strict=True)
arch = sys.argv[2:] or []
assert arch in ([], ["arm64"], ["x86_64"])
command = (["/usr/bin/arch", "-" + arch[0]] if arch else []) + [str(cli)]
count = 0
sample = b'[mcp_servers."desk.one"]\nenabled = true # keep\ncommand = "HiddenMarker"\nargs=["HiddenMarker"]\n'
other = b'{"mcpServers":{"z":{"disabled":false,"command":"HiddenMarker"}}}'
root = pathlib.Path(__file__).resolve().parents[2]
inputs = root / "Registry"

with tempfile.TemporaryDirectory(prefix="AHCore-") as folder:
    env = dict(HOME=folder, PATH=str(cli.parent) + ":/usr/bin:/bin", LANG="en_US.UTF-8")
    assert pathlib.Path(shutil.which("agenthub-check", path=env["PATH"])).resolve() == cli

    def run(args, payload=b"", code=0, structured=True):
        global count
        child = subprocess.run(command + (["--json"] if structured else []) + args, cwd=folder, env=env,
                               capture_output=True, input=payload, timeout=30)
        assert child.returncode == code, (args[:1], child.returncode, child.stderr[:48])
        assert b"HiddenMarker" not in child.stdout + child.stderr
        assert not (child.stdout if code else child.stderr)
        count += 1
        raw = child.stderr if code else child.stdout
        if not structured:
            return raw
        reply = json.loads(raw)
        assert reply["ok"] is (code == 0)
        assert len(raw) < 4096
        return reply

    assert b"stdin" in run(["--help"], structured=False)
    assert run(["doctor"])["network"] is False
    assert run(["tools"])["ids"][0] == "codex"
    assert run(["tools", "codex"])["formats"] == ["toml"]
    assert run(["tools", "HiddenMarker"], code=64)["error"] == "invalid_arguments"
    for fmt, payload in [("toml", sample), ("json", other), ("jsonc", b"// example\n" + other),
                         ("markdown", b"HiddenMarker\n"), ("registry", inputs.joinpath("tools.v1.json").read_bytes()),
                         ("gemini-enablement", b'{"x":{"enabled":false}}')]:
        assert run(["validate", fmt], payload)["bytes"] == len(payload)
    assert run(["validate", "json"], b'{\n"HiddenMarker":0,\n"HiddenMarker":1}', 65)["line"] == 3
    assert run(["validate", "json"], b"not json", 65)["error"] == "syntax"
    assert run(["validate", "registry"], b"{}", 65)["error"] == "schema"
    assert run(["validate", "gemini-enablement"], b'{"x":true}', 65)["error"] == "type"
    assert run(["validate", "markdown"], b"\xff", 65)["error"] == "invalidUTF8"
    assert run(["validate", "json"], b" " * 1048577, 65)["error"] == "limit"
    assert run(["validate", "xml"], code=64)["error"] == "invalid_arguments"
    first = run(["preview", "codex", "1", "off"], sample)
    assert first["line"] == 2 and first["removed"] == 4 and first["inserted"] == 5 and not first["written"]
    assert run(["preview", "antigravity", "1", "off"], other)["written"] is False
    assert run(["preview", "codex", "2", "off"], sample, 65)["error"] == "missing"
    assert run(["preview", "codex", "1", "on"], sample, 65)["error"] == "unchanged"
    assert run(["preview", "codex", "1", "off"], b"[mcp_servers.x]", 65)["error"] == "missing"
    assert run(["preview", "codex", "1", "off", "--insert"], b"[mcp_servers.x]", 0)["removed"] == 0
    for args in [["preview", "codex", "0", "off"], ["preview", "codex", "a", "on"], ["write"],
                 ["validate", "/HiddenMarker"], ["preview", "claude-code", "1", "off"],
                 ["preview", "devin-local", "1", "off"], ["validate", "json", "--file"]]:
        assert run(args, sample, 64)["error"] == "invalid_arguments"
    assert not list(pathlib.Path(folder).iterdir())
print("PASS", count, "offline CLI cases, including stderr, input limits, redaction and no working files")
