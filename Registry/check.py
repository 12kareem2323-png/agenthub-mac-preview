# /// script
# requires-python = ">=3.13"
# dependencies = ["jsonschema==4.26.0"]
# ///
"""Exercise the bundled registry draft using strings and in-memory copies only.

Run with uv run Registry/check.py. With the dependency cached, use --offline.
This is a test oracle, never an app permission check or a file discovery tool.
"""
from collections import Counter
from copy import deepcopy
from datetime import date
import json
from pathlib import Path, PurePosixPath

from jsonschema import Draft202012Validator, FormatChecker


HERE = Path(__file__).resolve().parent
REVIEW = date(2026, 12, 18)
# Changing these settings needs a new evidence review.
ROOTS = {
    "codex": ("environment", "CODEX_HOME"),
    "claude-code": ("environment", "CLAUDE_CONFIG_DIR"),
    "gemini-cli": ("environment", "GEMINI_CLI_HOME"),
    "devin-local": ("file-flag", "--config"),
}
TOGGLES = {
    "codex": ("boolean", "enabled", False),
    "gemini-cli": ("native-file", "enabled", False),
    "antigravity": ("boolean", "disabled", True),
    "devin-local": ("boolean", "disabled", True),
}


def require(condition, explanation):
    if not condition:
        raise ValueError(explanation)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"Duplicate JSON key {key!r}")
        result[key] = value
    return result


def reject_number(value):
    raise ValueError(f"Invalid JSON constant {value!r}")


def read(name):
    return json.loads((HERE / name).read_text(encoding="utf-8"),
                      object_pairs_hook=unique, parse_constant=reject_number)


def objects(value):
    if isinstance(value, dict):
        yield value
        for item in value.values():
            yield from objects(item)
    elif isinstance(value, list):
        for item in value:
            yield from objects(item)


def semantics(registry):
    tools = registry["tools"]
    identifiers = [item["id"] for item in tools]
    require(len(set(identifiers)) == len(tools), "Duplicate tool ID")
    opaque = {("home", ".claude.json")}
    for item in tools:
        opaque.update((s["scope"], s["path"]) for s in item["servers"] if s["access"] == "presence")
    for item in tools:
        name = item["id"]
        require(date.fromisoformat(item["lastVerified"]) <= REVIEW, f"Future review for {name}")
        for obj in objects(item):
            require(set(obj.get("evidence", ())) <= item["sources"].keys(), f"Unknown evidence for {name}")
        for server in item["servers"]:
            if (server["scope"], server["path"]) in opaque:
                require(server["access"] == "presence", f"Mixed permission for {name}")
        location = item["configLocation"]
        root = (location["kind"], location.get("name"))
        require(root == ROOTS.get(name, ("unconfirmed", None)), f"Unexpected config location for {name}")
        change = item["switching"]
        if name in TOGGLES or change["method"] in ("boolean", "native-file"):
            actual = (change["method"], change.get("field"), change.get("off"))
            require(actual == TOGGLES.get(name), f"Unexpected toggle for {name}")


def match(registry, case):
    # Pure paths allow deterministic testing on any OS. No probing or globbing
    # the computer's real project folders, even if a fixture contains a path.
    path = PurePosixPath(case["path"])
    result = []
    for item in registry["tools"]:
        rules = item["instructions"] + item["servers"]
        for rule in rules:
            if case["scope"] != rule["scope"]:
                continue
            if (rule.get("path") == case["path"] or
                    any(path.full_match(p, case_sensitive=True) for p in rule.get("patterns", ()))):
                result.append(item["id"])
                break
    return result


def main():
    schema = read("tools.schema.json")
    for node in objects(schema):
        for key in ("$ref", "$dynamicRef", "$recursiveRef"):
            require(node.get(key, "#").startswith("#"), "Nonlocal schema references are disallowed")
    Draft202012Validator.check_schema(schema)
    checker = FormatChecker()
    validator = Draft202012Validator(schema, format_checker=checker)
    registry = read("tools.v1.json")
    validator.validate(registry)
    semantics(registry)

    rejected = Counter()
    ids = set()
    for case in read("invalid-cases.json"):
        label = case["id"]
        require(label not in ids, f"Repeated negative case {label}")
        ids.add(label)
        altered = deepcopy(registry)
        destination = altered
        for part in case["location"][:-1]:
            destination = destination[part]
        destination[case["location"][-1]] = case["value"]
        if not validator.is_valid(altered):
            layer = "schema"
        else:
            try:
                semantics(altered)
            except ValueError:
                layer = "semantic"
            else:
                raise ValueError(f"Accepted invalid case {label}")
        require(case["layer"] == layer, f"Wrong validation layer for {label}")
        rejected[layer] += 1

    fixtures = read("scenarios.json")
    require(fixtures["contract"] == "relative-to-one-base", "Unexpected path contract")
    for case in fixtures["cases"]:
        actual = match(registry, case)
        require(actual == case["expected"], f"Unexpected matches for {case['path']!r} – {actual}")
    require(rejected["schema"] >= 19 and rejected["semantic"] >= 6, "Missing rejection fixtures")
    require(len(fixtures["cases"]) >= 25, "Missing path cases")
    print(f"PASS {len(registry['tools'])} registry entries, {rejected['schema']} schema rejections, "
          f"{rejected['semantic']} semantic rejections and {len(fixtures['cases'])} location cases")


if __name__ == "__main__":
    main()
