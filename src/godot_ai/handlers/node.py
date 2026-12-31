"""Shared handlers for node tools."""

from __future__ import annotations

from typing import Any

from godot_ai.handlers._readiness import require_writable_async
from godot_ai.runtime.direct import DirectRuntime
from godot_ai.tools._pagination import paginate


# Shared wire-level payload builder for scene-mutation commands. The
# `scene_file` guard is opt-in — callers who pass a non-empty value get
# EDITED_SCENE_MISMATCH on drift; empty is omitted so the plugin's
# `params.get("scene_file", "")` stays the single source of the "no guard"
# default and the wire payload / test assertions don't balloon.
def _mutation_params(scene_file: str, **extra) -> dict:
    params: dict = dict(extra)
    if scene_file:
        params["scene_file"] = scene_file
    return params


async def node_create(
    runtime: DirectRuntime,
    type: str = "",
    name: str = "",
    parent_path: str = "",
    scene_path: str = "",
    scene_file: str = "",
) -> dict:
    await require_writable_async(runtime)
    params = _mutation_params(
        scene_file,
        type=type,
        name=name,
        parent_path=parent_path,
    )
    if scene_path:
        params["scene_path"] = scene_path
    return await runtime.send_command("create_node", params)


async def node_find(
    runtime: DirectRuntime,
    name: str = "",
    type: str = "",
    group: str = "",
    offset: int = 0,
    limit: int = 100,
) -> dict:
    result = await runtime.send_command(
        "find_nodes",
        {"name": name, "type": type, "group": group},
    )
    return paginate(result.get("nodes", []), offset, limit, key="nodes")


async def node_get_properties(
    runtime: DirectRuntime,
    path: str,
    fields: list[str] | None = None,
    changed_only: bool = False,
) -> dict:
    params: dict = {"path": path}
    if fields:
        params["fields"] = fields
    if changed_only:
        params["changed_only"] = True
    return await runtime.send_command("get_node_properties", params)


async def node_get_children(runtime: DirectRuntime, path: str) -> dict:
    return await runtime.send_command("get_children", {"path": path})


async def node_get_groups(runtime: DirectRuntime, path: str) -> dict:
    return await runtime.send_command("get_groups", {"path": path})


async def node_delete(runtime: DirectRuntime, path: str, scene_file: str = "") -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "delete_node",
        _mutation_params(scene_file, path=path),
    )


async def node_reparent(
    runtime: DirectRuntime, path: str, new_parent: str, scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "reparent_node",
        _mutation_params(scene_file, path=path, new_parent=new_parent),
    )


async def node_set_property(
    runtime: DirectRuntime, path: str, property: str, value, scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "set_property",
        _mutation_params(scene_file, path=path, property=property, value=value),
    )


async def node_rename(
    runtime: DirectRuntime, path: str, new_name: str, scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "rename_node",
        _mutation_params(scene_file, path=path, new_name=new_name),
    )


async def node_build_tree(
    runtime: DirectRuntime,
    tree: dict[str, Any],
    parent_path: str = "",
    scene_file: str = "",
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "build_layout",
        _mutation_params(scene_file, tree=tree, parent_path=parent_path),
        ## The first use of a new material compiles shaders on the main thread.
        timeout=30.0,
    )


async def node_duplicate(
    runtime: DirectRuntime, path: str, name: str = "", scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "duplicate_node",
        _mutation_params(scene_file, path=path, name=name),
    )


async def node_move(runtime: DirectRuntime, path: str, index: int, scene_file: str = "") -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "move_node",
        _mutation_params(scene_file, path=path, index=index),
    )


async def node_add_to_group(
    runtime: DirectRuntime, path: str, group: str, scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "add_to_group",
        _mutation_params(scene_file, path=path, group=group),
    )


async def node_remove_from_group(
    runtime: DirectRuntime, path: str, group: str, scene_file: str = ""
) -> dict:
    await require_writable_async(runtime)
    return await runtime.send_command(
        "remove_from_group",
        _mutation_params(scene_file, path=path, group=group),
    )


async def node_rotate(
    runtime: DirectRuntime,
    path: str,
    degrees: float,
    axis: str = "y",
    relative: bool = False,
    scene_file: str = "",
) -> dict:
    """Rotate a node (2D or 3D) by degrees."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "rotate_node",
        _mutation_params(
            scene_file,
            path=path,
            degrees=degrees,
            axis=axis,
            relative=relative,
        ),
    )


async def node_scale(
    runtime: DirectRuntime,
    path: str,
    scale: Any = 1.0,
    relative: bool = False,
    scene_file: str = "",
) -> dict:
    """Scale a node (2D or 3D or Control)."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "scale_node",
        _mutation_params(
            scene_file,
            path=path,
            scale=scale,
            relative=relative,
        ),
    )


async def node_translate(
    runtime: DirectRuntime,
    path: str,
    offset: Any = None,
    relative: bool = True,
    scene_file: str = "",
) -> dict:
    """Translate / move a node (2D or 3D or Control)."""
    await require_writable_async(runtime)
    if offset is None:
        offset = [0.0, 0.0]
    return await runtime.send_command(
        "translate_node",
        _mutation_params(
            scene_file,
            path=path,
            offset=offset,
            relative=relative,
        ),
    )


async def node_call_method(
    runtime: DirectRuntime,
    path: str,
    method: str,
    args: list[Any] | None = None,
    scene_file: str = "",
) -> dict:
    """Call any method on a node in the edited scene."""
    await require_writable_async(runtime)
    return await runtime.send_command(
        "node_call_method",
        _mutation_params(
            scene_file,
            path=path,
            method=method,
            args=args or [],
        ),
    )
