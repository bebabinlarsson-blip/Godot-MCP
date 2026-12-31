"""Handler functions routing Project Export commands to Godot."""

from __future__ import annotations

from typing import Any

from godot_ai.handlers._readiness import require_writable_async
from godot_ai.runtime.direct import DirectRuntime


async def export_list_presets(
    runtime: DirectRuntime,
) -> dict[str, Any]:
    """List all export presets configured in export_presets.cfg."""
    return await runtime.send_command("export_list_presets", {}, timeout=10.0)


async def export_get_preset_info(
    runtime: DirectRuntime,
    preset_name: str,
) -> dict[str, Any]:
    """Get detailed configuration and options of an export preset."""
    return await runtime.send_command(
        "export_get_preset_info",
        {"preset_name": preset_name},
        timeout=10.0,
    )


async def export_run_export(
    runtime: DirectRuntime,
    preset_name: str,
    output_path: str = "",
    debug: bool = False,
    timeout_sec: float = 600.0,
) -> dict[str, Any]:
    """Run a headless project export for the specified preset."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "export_run_export",
        {
            "preset_name": preset_name,
            "output_path": output_path,
            "debug": debug,
            "timeout_sec": timeout_sec,
        },
        timeout=timeout_sec + 10.0,
    )


async def export_create_preset(
    runtime: DirectRuntime,
    preset_name: str,
    platform: str,
    export_path: str = "",
    options: dict[str, Any] | None = None,
    runnable: bool | None = None,
) -> dict[str, Any]:
    """Add a preset to export_presets.cfg."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "export_create_preset",
        {
            "preset_name": preset_name,
            "platform": platform,
            "export_path": export_path,
            "options": options or {},
            "runnable": runnable,
        },
    )


async def export_update_preset(
    runtime: DirectRuntime,
    preset_name: str,
    new_name: str = "",
    export_path: str = "",
    options: dict[str, Any] | None = None,
    runnable: bool | None = None,
) -> dict[str, Any]:
    """Change an existing export preset."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "export_update_preset",
        {
            "preset_name": preset_name,
            "new_name": new_name,
            "export_path": export_path,
            "options": options or {},
            "runnable": runnable,
        },
    )


async def export_remove_preset(runtime: DirectRuntime, preset_name: str) -> dict[str, Any]:
    """Remove an export preset."""
    await require_writable_async(runtime)
    return await runtime.send_command("export_remove_preset", {"preset_name": preset_name})
