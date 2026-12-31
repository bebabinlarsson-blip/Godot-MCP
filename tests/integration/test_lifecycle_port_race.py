"""An AI client may start its server at the same moment as the editor."""

from __future__ import annotations

import json
import shutil
from pathlib import Path

import pytest

from tests.integration._self_update_fixture import (
    PLUGIN_ROOT,
    godot_bin_or_skip,
    run_godot_editor,
)

pytestmark = pytest.mark.editor

DRIVER = """@tool
extends Node

const Lifecycle := preload("res://addons/godot_ai/utils/server_lifecycle.gd")

func _ready() -> void:
    if Engine.is_editor_hint():
        run.call_deferred()

func answer(manager, effect: String, result: Dictionary) -> Dictionary:
    manager.complete_effect(int(manager._episode.id), effect, result)
    return {
        "state": manager._episode.state,
        "reason": manager._episode.reason,
        "rechecks": manager.recover_launch_race(int(manager._episode.id)),
    }

## The editor closes, but Windows never proved whose the launched process is.
func stop_without_proof() -> Dictionary:
    var manager := Lifecycle.new()
    manager.configure({"automatic_effects": false})
    manager.start_server()
    var windows := OS.get_name() == "Windows"
    var pid := OS.create_process("ping", ["-n", "60", "127.0.0.1"]) if windows else 0
    var running := OS.is_process_running(pid) if windows else true
    manager._spawned_pid = pid
    manager.teardown_for_editor_exit()
    OS.delay_msec(500)
    return {
        "reason": "left_running",
        "rechecks": running and not (windows and OS.is_process_running(pid)),
    }

func run() -> void:
    var rows := {}
    for reason in ["occupied", "ws_occupied", "incompatible"]:
        var manager := Lifecycle.new()
        manager.configure({"automatic_effects": false})
        manager.start_server()
        rows[reason] = []
        for _attempt in 5:
            var row := answer(manager, Lifecycle.PROBE, {"outcome": "blocked", "reason": reason})
            rows[reason].append(row)
            if not row.rechecks:
                break
    for reason in ["launch_port_taken", "launch_unproven"]:
        var manager := Lifecycle.new()
        manager.configure({"automatic_effects": false})
        manager.start_server()
        manager.complete_effect(int(manager._episode.id), Lifecycle.PROBE, {"outcome": "free"})
        rows[reason] = [answer(manager, Lifecycle.LAUNCH, {"ok": false, "reason": reason})]
    rows["left_running"] = [stop_without_proof()]
    FileAccess.open("res://rows.json", FileAccess.WRITE).store_string(JSON.stringify(rows))
    get_tree().quit()
"""


def test_taken_port_is_checked_again_a_limited_number_of_times(tmp_path: Path) -> None:
    godot = godot_bin_or_skip()
    project = tmp_path / "race"
    shutil.copytree(PLUGIN_ROOT, project / "addons" / "godot_ai")
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Port race test"\n'
        '[autoload]\nDriver="*res://driver.gd"\n',
        encoding="utf-8",
    )
    (project / "driver.gd").write_text(DRIVER, encoding="utf-8")
    run_godot_editor(project, godot, allow_headless=False, timeout=60)

    rows = json.loads((project / "rows.json").read_text(encoding="utf-8"))
    rechecks = {reason: [row["rechecks"] for row in found] for reason, found in rows.items()}
    assert rechecks == {
        "occupied": [True] * 4 + [False],
        "ws_occupied": [True] * 4 + [False],
        "incompatible": [False],
        "launch_port_taken": [True],
        "launch_unproven": [False],
        # True: the launched process ran and was stopped with the editor.
        "left_running": [True],
    }
    # Every answer, retried or not, tells the dock why the server is not ready.
    assert all(row["reason"] == reason for reason, found in rows.items() for row in found)
