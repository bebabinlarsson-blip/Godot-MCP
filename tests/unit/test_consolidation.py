"""The 5.1 tool surface: complete descriptions, and old names that still work."""

from __future__ import annotations

import asyncio
import inspect
import json
import re
from pathlib import Path

import pytest

from godot_ai.tools._meta_tool import (
    MANAGE_OP_ALIASES,
    MANAGE_TOOL_HANDLERS,
    MANAGE_TOOL_OPS,
)
from godot_ai.tools.consolidation import (
    MERGED,
    RemovedOperation,
    resolve_legacy_call,
    tool_name_for,
)
from tests.conftest import create_test_server

## Every tool and op the last release before the merge listed.
OLD_SURFACE = json.loads(
    (Path(__file__).parent.parent / "fixtures" / "tool_surface_5_0_45.json").read_text(
        encoding="utf-8"
    )
)
## Belonged to the removed remote-access feature; there is no replacement.
REMOVED_TOOLS = {"cloud_manage"}


@pytest.fixture(scope="module")
def tools():
    server = create_test_server()
    return {tool.name: tool for tool in asyncio.run(server.list_tools())}


def test_tool_list_fits_clients_with_a_low_tool_limit(tools):
    assert len(tools) <= 50


def test_no_description_is_cut_by_claude_code(tools):
    """Claude Code 2.1 shows the first 4096 characters of a tool description."""
    assert {n: len(t.description) for n, t in tools.items() if len(t.description) > 4096} == {}


def test_every_op_is_described_with_its_real_parameters(tools):
    problems = []
    for tool_name, handlers in MANAGE_TOOL_HANDLERS.items():
        description = tools[tool_name].parameters["properties"]["op"]["description"]
        for op, handler in handlers.items():
            bullet = re.search(rf"^  - {op}\((.*?)\)\s*$", description, re.M | re.S)
            if bullet is None:
                problems.append(f"{tool_name}.{op}: no description")
                continue
            params = inspect.signature(handler).parameters
            if any(p.kind is inspect.Parameter.VAR_KEYWORD for p in params.values()):
                continue
            flat = bullet[1]
            for _ in range(3):
                flat = re.sub(r"\"[^\"]*\"|\[[^\[\]]*\]|\{[^{}]*\}|\([^()]*\)", "X", flat)
            named = {re.split(r"[=?:]", part)[0].strip() for part in flat.split(",")} - {""}
            problems += [
                f"{tool_name}.{op}: documents unknown parameter {name}"
                for name in sorted(named - set(params))
            ]
    assert not problems, "\n".join(problems)


def test_every_old_name_works_or_names_its_replacement(tools):
    problems = []
    for tool_name, ops in OLD_SURFACE.items():
        if tool_name in REMOVED_TOOLS:
            continue
        for op in ops or [None]:
            arguments = {} if op is None else {"op": op, "params": {}}
            canonical = MANAGE_OP_ALIASES.get(tool_name, {}).get(op)
            if canonical:
                arguments["op"] = canonical
            try:
                name, resolved = resolve_legacy_call(tool_name, arguments)
            except RemovedOperation as exc:
                assert "_manage" in str(exc) or "node_" in str(exc) or "script_" in str(exc), exc
                continue
            if name not in tools:
                problems.append(f"{tool_name}.{op} -> unknown tool {name}")
            elif name in MANAGE_TOOL_OPS:
                new_op = MANAGE_OP_ALIASES.get(name, {}).get(resolved["op"], resolved["op"])
                if new_op not in MANAGE_TOOL_OPS[name]:
                    problems.append(f"{tool_name}.{op} -> {name}.{new_op} does not exist")
    assert not problems, "\n".join(problems)


def test_old_op_aliases_of_merged_tools_survive_the_attach_bridge(tools):
    """The bridge translates the tool name before the server sees the op alias."""
    problems = []
    for domain in MERGED:
        for old in MANAGE_OP_ALIASES.get(tool_name_for(domain), {}):
            name, resolved = resolve_legacy_call(tool_name_for(domain), {"op": old})
            op = MANAGE_OP_ALIASES.get(name, {}).get(resolved["op"], resolved["op"])
            if op not in MANAGE_TOOL_OPS[name]:
                problems.append(f"{domain}.{old} -> {name}.{op}")
    assert not problems, "\n".join(problems)


def test_merged_domains_are_not_listed_as_tools(tools):
    assert not {f"{child}_manage" for child in MERGED} & set(tools)
