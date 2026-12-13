"""Local schema sanity check for .autosana/ (Python stdlib only).

Mirrors the documented top-level keys and layout rules from
Autosana/autosana-agent-plugin/skills/code-managed-flows/SKILL.md.
Use `autosana flows validate` for full YAML parsing when the CLI is installed.
"""

from __future__ import annotations

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent / ".autosana"

FLOW_KEYS = {
    "name",
    "instructions",
    "type",
    "key",
    "description",
    "app",
    "caching",
    "setup_hooks",
    "teardown_hooks",
}
SUITE_KEYS = {
    "name",
    "flows",
    "setup_flow",
    "description",
    "instructions",
    "setup_hooks",
    "teardown_hooks",
}
CONFIG_KEYS = {"apps", "default_platform", "environment"}


def top_level_keys(text: str) -> list[str]:
    keys: list[str] = []
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line.startswith((" ", "\t")) and ":" in line:
            keys.append(line.split(":", 1)[0].strip())
    return keys


def main() -> int:
    if not ROOT.is_dir():
        print(f"ERROR: missing {ROOT}", file=sys.stderr)
        return 1

    md = ROOT / "autosana.md"
    if md.is_file() and md.stat().st_size > 65536:
        print("ERROR: autosana.md exceeds 64 KiB", file=sys.stderr)
        return 1

    if (ROOT / "_suite.yaml").exists():
        print("ERROR: _suite.yaml cannot sit at .autosana/ root", file=sys.stderr)
        return 1

    cfg = ROOT / "config.yaml"
    if cfg.is_file():
        bad = set(top_level_keys(cfg.read_text(encoding="utf-8"))) - CONFIG_KEYS
        if bad:
            print(f"ERROR: config.yaml invalid keys: {sorted(bad)}", file=sys.stderr)
            return 1

    suites = sorted(ROOT.rglob("_suite.yaml"))
    flows = sorted(ROOT.rglob("*.flow.yaml"))
    if not suites or not flows:
        print("ERROR: expected at least one _suite.yaml and one *.flow.yaml", file=sys.stderr)
        return 1

    for s in suites:
        keys = top_level_keys(s.read_text(encoding="utf-8"))
        bad = set(keys) - SUITE_KEYS
        if bad or "name" not in keys:
            print(f"ERROR: {s}: bad={sorted(bad)} keys={keys}", file=sys.stderr)
            return 1

    for f in flows:
        txt = f.read_text(encoding="utf-8")
        keys = top_level_keys(txt)
        bad = set(keys) - FLOW_KEYS
        if bad or "name" not in keys or "instructions" not in keys:
            print(f"ERROR: {f}: bad={sorted(bad)} keys={keys}", file=sys.stderr)
            return 1
        if re.search(r"(?m)^instructions:\s*$", txt) is None and re.search(r"(?m)^instructions:\s+\S", txt) is None:
            print(f"ERROR: {f}: empty instructions", file=sys.stderr)
            return 1

    print(f".autosana/ OK | suites={len(suites)} | flows={len(flows)} | autosana.md={md.stat().st_size}B")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
