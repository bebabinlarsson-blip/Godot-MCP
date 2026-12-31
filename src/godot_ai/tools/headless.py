"""MCP tool for Godot standalone headless execution and CLI operations."""

from __future__ import annotations

from fastmcp import FastMCP

from godot_ai.handlers import headless as headless_handlers
from godot_ai.tools._meta_tool import register_manage_tool

_DESCRIPTION = """\
Standalone Headless Engine & CLI Management.

Ops:
  * run_script(script_path="", inline_code="", timeout_sec=60)
        Execute a GDScript file or inline code snippet in headless mode.

  * run_headless_scene(scene_path, quit_after_frames=60, timeout_sec=60)
        Execute a scene headlessly for testing or headless game simulation.

  * get_engine_info()
        Inspect Godot engine version, platform, and headless CLI capabilities.
"""


def register_headless_tools(mcp: FastMCP) -> None:
    register_manage_tool(
        mcp,
        tool_name="headless_manage",
        description=_DESCRIPTION,
        ops={
            "run_script": headless_handlers.headless_run_script,
            "run_headless_scene": headless_handlers.headless_run_headless_scene,
            "get_engine_info": headless_handlers.headless_get_engine_info,
        },
        read_resource_forms={
            "get_engine_info": None,
        },
    )
