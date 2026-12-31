#!/usr/bin/env python3
"""Rewrite the generated block of addons/godot_ai/tool_catalog.gd.

Run after adding, removing or renaming a tool:

    python script/generate-tool-catalog.py
"""

from __future__ import annotations

import asyncio
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "addons" / "godot_ai" / "tool_catalog.gd"
sys.path[:0] = [str(ROOT), str(ROOT / "src")]

from godot_ai.tools.consolidation import SUMMARIES  # noqa: E402
from godot_ai.tools.domains import DOMAINS, EXCLUDABLE_DOMAINS  # noqa: E402
from tests.conftest import create_test_server  # noqa: E402

LABELS = {"ui": "UI", "testing": "Tests"}
## The two domains that only have a named verb, so no rollup summary.
ABOUT = {
    "testing": "Run the project's GDScript test suites.",
    "batch": "Run several editor commands in one call.",
}


def _tools(exclude: set[str]) -> set[str]:
    return {t.name for t in asyncio.run(create_test_server(exclude_domains=exclude).list_tools())}


def render() -> str:
    full = _tools(set())
    rows = []
    for domain in DOMAINS:
        if domain not in EXCLUDABLE_DOMAINS:
            continue
        tools = sorted(full - _tools({domain}))
        label = LABELS.get(domain, domain.replace("_", " ").capitalize())
        about = SUMMARIES.get(domain) or ABOUT[domain]
        rows.append(
            f'\t{{"id": "{domain}", "label": "{label}", "count": {len(tools)}, '
            f'"tools": {json.dumps(tools)}, "about": {json.dumps(about, ensure_ascii=False)}}},'
        )
    return "const DOMAINS := [\n" + "\n".join(rows) + "\n]"


if __name__ == "__main__":
    text = CATALOG.read_text(encoding="utf-8")
    block = re.compile(r"^const DOMAINS := \[.*?^\]", re.DOTALL | re.MULTILINE)
    CATALOG.write_text(block.sub(lambda _: render(), text, count=1), encoding="utf-8", newline="\n")
