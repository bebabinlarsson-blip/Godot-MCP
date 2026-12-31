"""Which small tool domains are published inside a larger tool.

Every domain module still registers its own ``<domain>_manage`` ops. When the
full server is built, the domains listed in ``MERGED`` do not become tools of
their own: their ops are published by the parent tool, so an AI client sees a
short list of distinct tools instead of ~100 overlapping ones.

This module is data plus one pure function. It has no FastMCP import, because
the ``attach`` bridge uses it too: the bridge resolves tool names before the
backend sees them.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any


@dataclass(frozen=True)
class Merge:
    """Publish one domain's ops inside ``parent``.

    ``rename`` maps an op to its name in the parent tool; ops not listed keep
    their name. ``dropped`` maps an op that is no longer published to the
    sentence that tells a caller what to use instead.
    """

    parent: str
    rename: dict[str, str] = field(default_factory=dict)
    dropped: dict[str, str] = field(default_factory=dict)


def _prefixed(prefix: str, *ops: str) -> dict[str, str]:
    return {op: f"{prefix}_{op}" for op in ops}


## child domain -> where its ops live now.
MERGED: dict[str, Merge] = {
    "client": Merge("session", _prefixed("client", "status", "configure", "remove")),
    "undo_redo": Merge("editor", {"get_history": "undo_history"}),
    "editor_settings": Merge(
        "editor",
        {
            "get_setting": "settings_get",
            "set_setting": "settings_set",
            "list_settings": "settings_list",
            "get_editor_paths": "paths_get",
        },
    ),
    "plugin": Merge(
        "editor",
        {
            "list_plugins": "plugin_list",
            "set_plugin_enabled": "plugin_set_enabled",
            "scaffold_plugin": "plugin_scaffold",
        },
    ),
    "omni": Merge(
        "editor",
        {
            "call": "object_call",
            "get": "object_get",
            "set": "object_set",
            "inspect": "object_inspect",
            "ui_tree": "editor_ui_tree",
            "ui_click": "editor_ui_click",
            "ui_type": "editor_ui_type",
        },
        {
            "ping": 'use session_manage(op="ping")',
            "instantiate": 'use node_create, or resource_manage(op="create") for a resource',
            "instantiate_prefab": "use node_create with scene_path",
            "shader_create": 'use shader_manage(op="create")',
            "preset_motion": 'use the preset_* ops of animation_manage, for example "preset_pulse"',
        },
    ),
    "signal": Merge("node", _prefixed("signal", "list", "connect", "disconnect")),
    "autoload": Merge("project", _prefixed("autoload", "list", "add", "remove")),
    "localization": Merge(
        "project",
        {
            "scaffold_csv": "locale_scaffold_csv",
            "add_entry": "locale_add_entry",
            "get_locales": "locale_list",
            "set_locale": "locale_set",
            "translate": "locale_translate",
            "extract_strings": "locale_extract_strings",
        },
    ),
    "api": Merge("script"),
    "loader": Merge(
        "resource",
        {
            "start_load": "threaded_load_start",
            "get_status": "threaded_load_status",
            "get_resource": "threaded_load_get",
        },
    ),
    "curve": Merge(
        "resource",
        {"create_curve_2d": "create_bezier_2d", "create_curve_3d": "create_bezier_3d"},
    ),
    "testing": Merge("editor", {"results_get": "test_results_get"}),
    "input_event": Merge(
        "game",
        dropped={
            "get_input_state": 'use game_manage(op="input_state", actions=[...])',
            "simulate_action": 'use game_manage(op="input_action")',
            "simulate_key": 'use game_manage(op="input_key")',
            "simulate_mouse_button": 'use game_manage(op="input_mouse", event="button")',
            "simulate_mouse_motion": 'use game_manage(op="input_mouse", event="motion")',
            "replay_macro": 'use game_manage(op="input_sequence")',
        },
    ),
    "theme": Merge(
        "ui",
        _prefixed(
            "theme",
            "create",
            "set_color",
            "set_constant",
            "set_font_size",
            "set_stylebox_flat",
            "apply",
            "apply_preset",
        ),
    ),
    "font": Merge("ui"),
    "animation_tree": Merge(
        "animation",
        {
            "scaffold_state_machine": "tree_scaffold_state_machine",
            "add_state": "tree_add_state",
            "add_transition": "tree_add_transition",
            "scaffold_blend_tree": "tree_scaffold_blend_tree",
            "get_tree_info": "tree_get_info",
        },
    ),
    "tween": Merge(
        "animation",
        {
            "create": "tween_create",
            "preset_animation": "tween_preset",
            "generate_code": "tween_generate_code",
        },
    ),
    "skeleton": Merge("animation"),
    "texture": Merge("material"),
    "shader_global": Merge("shader"),
    "visual_shader": Merge(
        "shader",
        {
            "create_visual_shader": "visual_create",
            "add_node": "visual_add_node",
            "connect_nodes": "visual_connect_nodes",
            "get_graph": "visual_get_graph",
        },
    ),
    "compute": Merge(
        "shader",
        {
            "create_shader": "compute_create",
            "get_device_info": "compute_device_info",
            "run_compute": "compute_run",
        },
    ),
    "viewport": Merge("camera", {"set_properties": "set_viewport_properties"}),
    "xr": Merge("camera"),
    "recording": Merge("camera"),
    "audio_effect": Merge(
        "audio",
        {
            "add_effect_to_bus": "bus_add_effect_class",
            "configure_effect": "bus_configure_effect",
            "remove_effect": "bus_remove_effect",
            "list_bus_effects": "bus_list_effects",
        },
    ),
    "character": Merge(
        "gameplay", {"scaffold_2d": "character_scaffold_2d", "scaffold_3d": "character_scaffold_3d"}
    ),
    "dialogue": Merge(
        "gameplay",
        {"scaffold_system": "dialogue_scaffold_system", "create_dialogue": "dialogue_create"},
    ),
    "save": Merge(
        "gameplay",
        {
            "scaffold_save_system": "save_scaffold_system",
            "save_slot": "save_slot_write",
            "load_slot": "save_slot_load",
            "list_slots": "save_slot_list",
            "delete_slot": "save_slot_delete",
        },
    ),
    "fsm": Merge("gameplay"),
    "tileset": Merge("tilemap"),
    "gridmap": Merge("tilemap"),
    "physics_query": Merge(
        "physics",
        {"intersect_ray_2d": "raycast_2d", "intersect_ray_3d": "raycast_3d"},
        {
            "intersect_point_2d": 'use physics_manage(op="query_point_2d", point=[x, y])',
            "intersect_point_3d": 'use physics_manage(op="query_point_3d", point=[x, y, z])',
        },
    ),
    "body": Merge("physics", {"scaffold_character_body": "create_character_body"}),
    "joint": Merge("physics"),
    "nav_query": Merge("navigation"),
    "gi": Merge("rendering"),
    "light": Merge(
        "rendering",
        {"scaffold_decal": "create_decal"},
        {
            "scaffold_probe": "use create_reflection_probe, create_voxel_gi or create_lightmap_gi "
            "of rendering_manage"
        },
    ),
    "world": Merge("rendering", {"get_world_info": "get_environment_info"}),
    "occluder": Merge("rendering"),
    "geometry": Merge("mesh"),
    "csg": Merge("mesh"),
    "parallax": Merge("sprite"),
    "display": Merge("system", {"set_mode": "set_window_mode"}),
    "profiler": Merge(
        "system",
        dropped={"get_monitors": 'use editor_manage(op="monitors_get")'},
    ),
    "config": Merge("system"),
    "crypto": Merge("system"),
    "http": Merge("network"),
    "multiplayer": Merge("network"),
    "pck": Merge("export"),
    "headless": Merge(
        "export",
        dropped={
            "export_project_cli": 'use export_manage(op="run_export")',
            "reimport_assets_cli": 'use filesystem_manage(op="reimport")',
        },
    ),
}

## Two former omni ops belong with their subject, not with the editor tool.
RELOCATED_OPS: dict[tuple[str, str], tuple[str, str]] = {
    ("omni", "eval"): ("editor", "eval"),
    ("omni", "mesh_primitive"): ("mesh", "add_primitive"),
    ("omni", "collision_shape"): ("physics", "add_collision_shape"),
}

## One sentence per published rollup: what it is for. First line of the tool
## description, so a client can pick the right tool from the list alone.
SUMMARIES: dict[str, str] = {
    "session": "Connected Godot editors, and setup of AI clients that connect to them.",
    "editor": "The Godot editor itself: selection, undo, editor settings, plugins, "
    "running GDScript, calling any engine object, and the editor's own UI.",
    "scene": "Scene files: create, save as, list open scenes, place many instances, "
    "diagnose problems.",
    "filesystem": "Project files under res://: read, write, move, delete, search, import, "
    "and download free assets.",
    "input_map": "The project's input actions, and the keys, mouse and gamepad buttons "
    "bound to them.",
    "particle": "2D and 3D GPU/CPU particle effects, with presets.",
    "path": "Path2D/Path3D nodes and the curves they follow.",
    "custom": "Tools that addons in the open project have registered themselves.",
    "node": "Nodes in the edited scene (children, move, transform, groups, methods) "
    "and their signal connections.",
    "project": "Project settings, main scene, autoload singletons and translations.",
    "script": "Read, search and check GDScript files, and look up engine classes.",
    "resource": "Resource files (.tres): find, create, assign; environments, collision "
    "shapes, noise, gradients and curves; background loading.",
    "game": "The RUNNING game: inspect its nodes and UI, press keys, move the mouse, "
    "pause, step frames and run playtests. The game has to be running.",
    "ui": "Control-node user interfaces: layout, ready-made screens, themes and fonts.",
    "animation": "AnimationPlayer clips, sprite-sheet animation, AnimationTree, tweens "
    "and skeletons.",
    "material": "Materials and textures: create, edit, assign.",
    "shader": "Shader files, visual shaders, global shader parameters and compute shaders.",
    "camera": "2D and 3D cameras, SubViewports, split screen, XR rigs and movie recording.",
    "audio": "Audio players, buses, bus effects and generated sound effects.",
    "gameplay": "Ready-made game systems written into the project: player characters, "
    "state machines, dialogue and save games.",
    "tilemap": "TileMapLayer cells, TileSet resources and 3D GridMaps.",
    "physics": "Collision shapes, bodies, joints, sensors, ray and shape queries, and "
    "layer names, in 2D and 3D.",
    "navigation": "Navigation regions, agents, links, obstacles and path queries.",
    "rendering": "Lights, sky, fog, post effects, decals, global illumination and occluders.",
    "mesh": "3D meshes, primitives, CSG shapes and 2D polygon geometry.",
    "sprite": "Animated sprites, MultiMesh, Line2D, parallax and canvas layers.",
    "system": "Window and display, OS and time, memory and render statistics, config "
    "files, JSON and hashing.",
    "network": "HTTP requests, sockets and high-level multiplayer.",
    "export": "Build the project from its export presets, PCK files and headless runs.",
}

## Named tools that were the same as a rollup op.
RENAMED_TOOLS: dict[str, tuple[str, str]] = {"ping": ("session_manage", "ping")}


def tool_name_for(domain: str) -> str:
    return "test_manage" if domain == "testing" else f"{domain}_manage"


def domain_for(tool_name: str) -> str:
    return "testing" if tool_name == "test_manage" else tool_name.removesuffix("_manage")


_CHILD_BY_TOOL = {tool_name_for(child): child for child in MERGED}


def published_op(domain: str, op: str) -> tuple[str, str] | None:
    """Return ``(domain, op)`` as published today, or None when it was dropped."""
    if (domain, op) in RELOCATED_OPS:
        return RELOCATED_OPS[(domain, op)]
    merge = MERGED.get(domain)
    if merge is None:
        return domain, op
    if op in merge.dropped:
        return None
    return merge.parent, merge.rename.get(op, op)


class RemovedOperation(ValueError):
    """An old tool/op pair that no longer exists; the message names the replacement."""


def resolve_legacy_call(
    tool_name: str, arguments: dict[str, Any] | None
) -> tuple[str, dict[str, Any] | None]:
    """Translate a call that uses a pre-5.1 tool name; other calls pass unchanged."""
    if tool_name in RENAMED_TOOLS:
        new_tool, op = RENAMED_TOOLS[tool_name]
        args = dict(arguments or {})
        translated: dict[str, Any] = {"op": op}
        if "session_id" in args:
            translated["session_id"] = args.pop("session_id")
        if args:
            translated["params"] = args
        return new_tool, translated

    domain = _CHILD_BY_TOOL.get(tool_name)
    if domain is None:
        return tool_name, arguments
    args = dict(arguments or {})
    op = args.get("op")
    if not isinstance(op, str):
        return tool_name_for(MERGED[domain].parent), args
    target = published_op(domain, op)
    if target is None:
        raise RemovedOperation(f"{tool_name}.{op} was removed: {MERGED[domain].dropped[op]}.")
    args["op"] = target[1]
    return tool_name_for(target[0]), args
