"""Exclusion-aware MCP capability advertising (#772).

Domain exclusion has always been honored by registration, but the
``instructions`` string was a static literal finalized before the exclude
set was computed — an excluded tool read as a discovery failure instead of
a configuration. These tests pin:

  - the size of the no-exclusion output;
  - omission of excluded domains' named verbs and rollup lines, plus the
    trailing "Excluded domains" section;
  - the named-verb count in the header against live registration, for
    several exclusion sets, so the two can't drift apart again;
  - the ``exclude_domains`` metadata on ``session_manage(op="list")``.
"""

from __future__ import annotations

import asyncio
import re

import pytest

from godot_ai.server import build_instructions
from godot_ai.tools._meta_tool import MANAGE_TOOL_HANDLERS
from tests.conftest import create_test_server as create_server


def _registered_tools(exclude: set[str] | None = None) -> set[str]:
    """Return tool names registered for the requested domain exclusions."""
    server = create_server(exclude_domains=exclude)
    return {t.name for t in asyncio.run(server.list_tools())}


def _registered_tool(name: str):
    """Return one registered tool definition by name."""
    server = create_server()
    return next(tool for tool in asyncio.run(server.list_tools()) if tool.name == name)


def test_editor_state_description_teaches_code_mode_call_signature():
    """The editor-state description should teach the Pi call signature."""
    description = _registered_tool("editor_state").description

    assert "call('godot-ai', 'editor_state', {})" in description
    assert "readResource('godot-ai', 'godot://scene/current')" in description
    assert "godot-ai/get_editor_state" in description


def test_scene_and_node_descriptions_explain_persistence_and_subresources():
    """Scene and node descriptions should explain persistence semantics."""
    scene_tool = _registered_tool("scene_manage")
    scene_description = scene_tool.parameters["properties"]["op"]["description"]
    node_description = _registered_tool("node_set_property").description

    assert "later node_create/node_set_property mutations remain" in scene_description
    assert "until scene_save or save_as is called" in scene_description
    assert "[sub_resource]" in node_description
    assert '"resource_path": "res://meshes/box.tres"' in node_description


# --- no exclusions ---


def test_no_exclusions_has_no_exclusion_section_and_stays_short():
    """Clients load this text into every conversation, so its size is a cost."""
    text = build_instructions(set())
    assert "Excluded domains" not in text
    assert len(text) < 6000


def test_create_server_wires_builder_into_instructions():
    assert create_server().instructions == build_instructions(set())
    assert create_server(exclude_domains={"audio"}).instructions == build_instructions({"audio"})


# --- exclusion-aware output ---


def test_excluded_domain_dropped_and_named_in_trailing_section():
    text = build_instructions({"audio"})
    assert "audio_manage" not in text
    assert "Excluded domains (not registered on this server): audio." in text
    assert "Core tools for core-bearing domains remain available." in text


def test_multiple_exclusions_listed_sorted():
    text = build_instructions({"theme", "audio"})
    assert "audio_manage" not in text
    assert "theme_manage" not in text
    assert "Excluded domains (not registered on this server): audio, theme." in text


def test_core_bearing_exclusion_names_surviving_core_tools():
    text = build_instructions({"node"})
    ## Non-core node surface gone from the advertised map...
    assert "node_manage" not in text
    assert "node_create" not in text
    ## ...but the core verb line stays, and the caveat names the survivor.
    assert "node_get_properties               — full property snapshot" in text
    assert (
        "Excluded domains (not registered on this server): node. "
        "Core tools for core-bearing domains remain available: node_get_properties." in text
    )


# --- named-verb count and tool mentions track live registration ---


@pytest.mark.parametrize(
    "exclude",
    [
        (),
        ("audio",),
        ("editor",),
        ("script", "animation"),
        ("node", "editor", "scene"),
        ("project", "testing", "batch"),
    ],
    ids=lambda e: ",".join(e) or "none",
)
def test_advertised_surface_matches_live_registration(exclude: tuple[str, ...]):
    """The header count and tool mentions must track what actually registered.

    Instructions count comes from the display tables in server.py;
    registration comes from create_server's gating — comparing them here is
    what prevents the two from drifting apart again (the original #772 bug
    was exactly such a drift, hardcoded as "19 named verbs").
    """
    exclude_set = set(exclude)
    server = create_server(exclude_domains=exclude_set)
    tools = {t.name for t in asyncio.run(server.list_tools())}
    named = {t for t in tools if not t.endswith("_manage")}
    text = server.instructions

    header = re.search(r"Tool surface — (\d+) named verbs", text)
    assert header, "named-verb count header missing from instructions"
    assert int(header.group(1)) == len(named)

    ## Every registered tool (named verb or rollup) is advertised.
    for tool in tools:
        assert tool in text, f"registered tool {tool} missing from instructions"

    ## Every tool dropped by the exclusion is absent from the capability
    ## sections (the static closing guidance may reference optional tools
    ## like logs_read, so only the surface above "Resources (" is checked).
    capability_sections = text.split("Resources (")[0]
    for tool in _registered_tools() - tools:
        assert tool not in capability_sections, (
            f"excluded tool {tool} still advertised in instructions"
        )


# --- session_manage(op="list") metadata ---


class _FakeRuntime:
    active_session_id = None

    def list_sessions(self):
        return []


def test_session_list_carries_exclusion_list():
    create_server(exclude_domains={"audio"})
    handler = MANAGE_TOOL_HANDLERS["session_manage"]["list"]
    result = handler(_FakeRuntime())
    assert result["exclude_domains"] == ["audio"]
    assert result["count"] == 0


def test_session_list_exclusion_list_empty_by_default():
    create_server()
    handler = MANAGE_TOOL_HANDLERS["session_manage"]["list"]
    result = handler(_FakeRuntime())
    assert result["exclude_domains"] == []
