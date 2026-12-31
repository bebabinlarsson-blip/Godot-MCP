"""Import settings, export presets, mesh library, collision, branch, tile data and key ops."""

from __future__ import annotations

import pytest

from godot_ai.handlers import animation, export, filesystem, gridmap, physics, scene, tileset
from godot_ai.runtime.direct import DirectRuntime
from godot_ai.sessions.registry import SessionRegistry


class StubClient:
    async def send(self, command, params=None, **_kwargs):
        self.command, self.params = command, params or {}
        return {"ok": True}


CASES = [
    (filesystem.filesystem_get_import_settings, {"path": "res://a.png"}, "import_settings_get"),
    (
        filesystem.filesystem_set_import_settings,
        {"path": "res://a.png", "options": {"mipmaps/generate": True}},
        "import_settings_set",
    ),
    (export.export_create_preset, {"preset_name": "W", "platform": "Web"}, "export_create_preset"),
    (export.export_update_preset, {"preset_name": "W", "new_name": "X"}, "export_update_preset"),
    (export.export_remove_preset, {"preset_name": "W"}, "export_remove_preset"),
    (gridmap.gridmap_create_library, {"save_path": "res://l.tres"}, "gridmap_create_library"),
    (physics.physics_collision_from_mesh, {"path": "/Main/M"}, "physics_collision_from_mesh"),
    (
        scene.scene_save_branch_as_scene,
        {"path": "/Main/B", "save_path": "res://b.tscn"},
        "scene_save_branch",
    ),
    (
        tileset.tileset_add_custom_data_layer,
        {"tileset_path": "res://t.tres", "name": "damage", "type": "int"},
        "tileset_add_custom_data_layer",
    ),
    (
        tileset.tileset_set_tile_data,
        {"tileset_path": "res://t.tres", "source_id": 0},
        "tileset_set_tile_data",
    ),
    (
        tileset.tileset_get_tile_data,
        {"tileset_path": "res://t.tres", "source_id": 0},
        "tileset_get_tile_data",
    ),
    (
        animation.animation_insert_key,
        {"player_path": "/Main/AP", "animation_name": "a", "time": 1.0},
        "animation_insert_key",
    ),
    (
        animation.animation_change_key,
        {"player_path": "/Main/AP", "animation_name": "a", "key_index": 0},
        "animation_change_key",
    ),
    (
        animation.animation_delete_key,
        {"player_path": "/Main/AP", "animation_name": "a", "key_index": 0},
        "animation_delete_key",
    ),
]


@pytest.mark.parametrize(("handler", "kwargs", "command"), CASES, ids=[c[2] for c in CASES])
async def test_op_forwards_to_its_plugin_command(handler, kwargs, command):
    client = StubClient()
    runtime = DirectRuntime(registry=SessionRegistry(), client=client)

    await handler(runtime, **kwargs)

    assert client.command == command
    # Every argument the caller gave reaches the plugin under the same name.
    assert {key: client.params.get(key) for key in kwargs} == kwargs
