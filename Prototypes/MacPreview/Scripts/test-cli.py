"""Check only the tool just built. Run it without access to the build directory as cwd."""
from pathlib import Path
import json
import subprocess
import sys

path = Path(sys.argv[1]).resolve(strict=True)

def check(*args, status=0):
    res = subprocess.run([path, *args], capture_output=True, text=True, cwd="/tmp", timeout=12)
    if res.returncode != status:
        raise SystemExit(f"Unexpected status {res.returncode} for {args[0]}")
    return res.stdout if status == 0 else res.stderr

assert "agenthub-preview" in check("--help")
assert json.loads(check("--json", "doctor"))["network"] is False
assert len(json.loads(check("agents", "--json"))["agents"]) == 6
assert len(json.loads(check("tasks", "--json"))["tasks"]) == 4
assert "plain English" in check("rules", "review", "codex", "--add", "plain")
assert "private keys" not in check("rules", "code", "codex", "--omit", "secrets")
assert check("rules", "everyday", "cursor").startswith("---\n")
assert json.loads(check("rules", "research", "antigravity", "--json"))["markdown"].startswith("# ")
bad = check("--json","rules","invalid","never-echo-this", status=64)
assert "never-echo-this" not in bad and json.loads(bad)["ok"] is False
assert "supported" in check("rules","code","codex","--add","plain","--add","plain",status=64)
print("10 CLI checks passed.")
