"""Real EditorSettings and sockets exercise the optional v4 endpoint pair."""

import json
import shutil
import socket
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
const Config := preload("res://addons/godot_ai/client_configurator.gd")
var failures: Array[String] = []
var checks := 0

func _ready() -> void:
    if Engine.is_editor_hint():
        run.call_deferred()

func check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failures.append(message)

func run() -> void:
    var es := EditorInterface.get_editor_settings()
    var old_http := int(OS.get_environment("OLD_HTTP_PORT"))
    var old_ws := int(OS.get_environment("OLD_WS_PORT"))
    es.set_setting("godot_ai/http_port", old_http)
    es.set_setting("godot_ai/ws_port", old_ws)
    es.erase(Config.SETTING_V4_ENDPOINT_PORTS)
    Config.ensure_settings_registered()
    check(not es.has_setting(Config.SETTING_V4_ENDPOINT_PORTS),
        "registration must not seed an override")
    check(Config.http_port() == old_http and Config.ws_port() == old_ws,
        "historical custom pair retained")
    var legacy_edit := Config.apply_endpoint_settings({"http_port": old_http})
    check(legacy_edit.ok and not es.has_setting(Config.SETTING_V4_ENDPOINT_PORTS),
        "ordinary legacy edits stay legacy")

    for invalid in [null, {}, [], {"http_port": old_http},
        {"http_port": old_http, "ws_port": old_ws, "extra": 1},
        {"http_port": true, "ws_port": old_ws},
        {"http_port": 1500.5, "ws_port": old_ws},
        {"http_port": NAN, "ws_port": old_ws},
        {"http_port": 0, "ws_port": old_ws},
        {"http_port": 65536, "ws_port": old_ws},
        {"http_port": old_http, "ws_port": old_http}]:
        es.set_setting(Config.SETTING_V4_ENDPOINT_PORTS, invalid)
        # EditorSettings removes a setting assigned null; absence is intentional.
        if not es.has_setting(Config.SETTING_V4_ENDPOINT_PORTS):
            continue
        var status := Config.v4_endpoint_ports_status()
        check(not status.ok and status.present and not str(status.error).is_empty(),
            "invalid present pair has explicit error")
        check(Config.http_port() == 0 and Config.ws_port() == 0, "invalid pair must not fall back")
    var pair := {"http_port": old_http + 1, "ws_port": old_ws + 1}
    es.set_setting(Config.SETTING_V4_ENDPOINT_PORTS, pair.duplicate())
    check(Config.http_port() == pair.http_port and Config.ws_port() == pair.ws_port,
        "effective reads use the stored pair")
    var changed := Config.apply_endpoint_settings({"http_port": old_http})
    check(changed.ok and Config.http_port() == old_http and Config.ws_port() == pair.ws_port,
        "port delta merges effective pair")
    var before: Dictionary = es.get_setting(Config.SETTING_V4_ENDPOINT_PORTS).duplicate()
    var refused := Config.apply_endpoint_settings({"ws_port": old_http})
    check(not refused.ok and es.get_setting(Config.SETTING_V4_ENDPOINT_PORTS) == before,
        "equal-port edit is atomic refusal")
    var other := Config.apply_endpoint_settings({"telemetry_enabled": false})
    check(other.ok and es.get_setting(Config.SETTING_V4_ENDPOINT_PORTS) == before,
        "non-port edit does not change pair")
    check(int(es.get_setting("godot_ai/http_port")) == old_http
        and int(es.get_setting("godot_ai/ws_port")) == old_ws,
        "override edits leave legacy settings intact")
    var file := FileAccess.open("res://result.json", FileAccess.WRITE)
    file.store_string(JSON.stringify({"checks": checks, "failures": failures}))
    get_tree().quit()
"""


def test_optional_v4_endpoint_pair_preserves_legacy_and_refuses_malformed(tmp_path: Path) -> None:
    godot = godot_bin_or_skip()
    project = tmp_path / "endpoint-settings"
    shutil.copytree(PLUGIN_ROOT, project / "addons" / "godot_ai")
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Endpoint settings test"\n'
        '[autoload]\nEndpointDriver="*res://driver.gd"\n',
        encoding="utf-8",
    )
    (project / "driver.gd").write_text(DRIVER, encoding="utf-8")
    environment = {
        "APPDATA": str(tmp_path / "roaming"),
        "LOCALAPPDATA": str(tmp_path / "local"),
        "XDG_CONFIG_HOME": str(tmp_path / "config"),
        "HOME": str(tmp_path / "home"),
        "GODOT_AI_DISABLE_TELEMETRY": "true",
    }
    for key in ("APPDATA", "LOCALAPPDATA", "XDG_CONFIG_HOME", "HOME"):
        Path(environment[key]).mkdir()
    with socket.socket() as http_socket, socket.socket() as ws_socket:
        http_socket.bind(("127.0.0.1", 0))
        ws_socket.bind(("127.0.0.1", 0))
        http_socket.listen()
        ws_socket.listen()
        environment.update(
            OLD_HTTP_PORT=str(http_socket.getsockname()[1]),
            OLD_WS_PORT=str(ws_socket.getsockname()[1]),
        )
        log = run_godot_editor(
            project, godot, allow_headless=False, timeout=90, environment=environment
        )
    assert "SCRIPT ERROR:" not in log
    result = json.loads((project / "result.json").read_text(encoding="utf-8"))
    assert result["failures"] == [], result
    assert result["checks"] >= 28, result


def test_client_port_getters_resolve_absent_valid_and_malformed_v4_settings(tmp_path: Path) -> None:
    project = tmp_path / "client-port-settings"
    shutil.copytree(PLUGIN_ROOT, project / "addons/godot_ai")
    (project / "project.godot").write_text(
        'config_version=5\n[autoload]\nDriver="*res://driver.gd"\n',
        encoding="utf-8",
    )
    (project / "driver.gd").write_text(
        """@tool
extends Node
const Config = preload("res://addons/godot_ai/client_configurator.gd")
func _ready() -> void:
    if Engine.is_editor_hint(): run.call_deferred()
func run() -> void:
    var settings := EditorInterface.get_editor_settings()
    var rows := []
    settings.set_setting("godot_ai/http_port", 18200)
    settings.set_setting("godot_ai/ws_port", 19200)
    for seed in [null, {"http_port": 18231, "ws_port": 19231},
            {"http_port": "malformed", "nested": [1, 2]}]:
        if seed == null:
            settings.erase(Config.SETTING_V4_ENDPOINT_PORTS)
        else:
            settings.set_setting(Config.SETTING_V4_ENDPOINT_PORTS, seed.duplicate(true))
        rows.append({"seed": seed,
            "present": settings.has_setting(Config.SETTING_V4_ENDPOINT_PORTS),
            "http_port": Config.http_port(), "ws_port": Config.ws_port()})
    var file := FileAccess.open("res://result.json", FileAccess.WRITE)
    file.store_string(JSON.stringify(rows))
    file.close()
    get_tree().quit()
""",
        encoding="utf-8",
    )
    environment = {"GODOT_AI_DISABLE_TELEMETRY": "true"}
    for key in ("APPDATA", "LOCALAPPDATA", "HOME", "XDG_CONFIG_HOME"):
        directory = tmp_path / key.lower()
        directory.mkdir()
        environment[key] = str(directory)
    log = run_godot_editor(
        project,
        godot_bin_or_skip(),
        allow_headless=True,
        environment=environment,
    )
    assert "SCRIPT ERROR" not in log, log
    rows = json.loads((project / "result.json").read_bytes())
    assert len(rows) == 3, rows
    assert rows[0] == {"seed": None, "present": False, "http_port": 18200, "ws_port": 19200}
    assert rows[1] == {
        "seed": {"http_port": 18231, "ws_port": 19231},
        "present": True,
        "http_port": 18231,
        "ws_port": 19231,
    }
    assert rows[2] == {
        "seed": {"http_port": "malformed", "nested": [1, 2]},
        "present": True,
        "http_port": 0,
        "ws_port": 0,
    }
