"""Handler functions routing headless CLI and script execution commands to Godot."""

from __future__ import annotations

from typing import Any

from godot_ai.handlers._readiness import require_writable_async
from godot_ai.runtime.direct import DirectRuntime


async def headless_run_script(
    runtime: DirectRuntime,
    script_path: str = "",
    inline_code: str = "",
    timeout_sec: float = 60.0,
) -> dict[str, Any]:
    """Run a GDScript file or snippet in a second, windowless Godot."""
    await require_writable_async(runtime)
    params: dict[str, Any] = {
        "script_path": script_path,
        "inline_code": inline_code,
        "timeout_sec": timeout_sec,
    }
    return await runtime.send_command("headless_run_script", params, timeout=timeout_sec + 10.0)


async def headless_run_headless_scene(
    runtime: DirectRuntime,
    scene_path: str,
    quit_after_frames: int = 60,
    timeout_sec: float = 60.0,
) -> dict[str, Any]:
    """Run a scene in a second, windowless Godot and return its output."""
    await require_writable_async(runtime)
    params: dict[str, Any] = {
        "scene_path": scene_path,
        "quit_after_frames": quit_after_frames,
        "timeout_sec": timeout_sec,
    }
    return await runtime.send_command(
        "headless_run_headless_scene", params, timeout=timeout_sec + 10.0
    )


async def headless_get_engine_info(
    runtime: DirectRuntime,
) -> dict[str, Any]:
    """Inspect Godot engine version, platform, and headless CLI capabilities."""
    return await runtime.send_command("headless_get_engine_info", {}, timeout=10.0)
