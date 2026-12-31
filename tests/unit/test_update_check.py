"""The plugin only announces a newer fork release; it never downloads or installs one."""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]

CHECK = """extends SceneTree

const Manager := preload("res://addons/godot_ai/utils/update_manager.gd")


func _case(tag: String, extra: Dictionary = {}, code: int = 200) -> void:
\tvar data := {"tag_name": tag, "draft": false, "prerelease": false}
\tdata.merge(extra, true)
\tvar body := JSON.stringify(data).to_utf8_buffer()
\tvar found: Dictionary = Manager.parse_releases_response(0, code, body, "5.0.45+local")
\tprint("CASE ", found.get("url", "none"))


func _initialize() -> void:
\t_case("v5.1.0")
\t_case("v5.0.45")
\t_case("v4.9.9")
\t_case("5.1.0")
\t_case("v5.1.0-rc1")
\t_case("v5.1.0", {"draft": true})
\t_case("v5.1.0", {"prerelease": true})
\t_case("v5.1.0", {}, 404)
\tvar manager: Node = Manager.new()
\troot.add_child(manager)
\tmanager.check_for_updates()
\tprint("CHILDREN ", manager.get_child_count())
\tmanager._check_request = HTTPRequest.new()
\tmanager._on_check_completed(HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray())
\tquit()
"""


def test_update_check_is_notify_only_and_skips_headless(tmp_path: Path) -> None:
    godot = shutil.which(os.environ.get("GODOT_BIN") or "godot")
    if godot is None:
        pytest.skip("GODOT_BIN is not set and godot is not on PATH")
    shutil.copytree(ROOT / "addons" / "godot_ai", tmp_path / "addons" / "godot_ai")
    (tmp_path / "project.godot").write_text("config_version=5\n", encoding="utf-8")
    (tmp_path / "check.gd").write_text(CHECK, encoding="utf-8")
    env = dict(os.environ)
    for name in ("HOME", "APPDATA", "LOCALAPPDATA", "XDG_CONFIG_HOME", "XDG_DATA_HOME"):
        env[name] = str(tmp_path / "home")

    def run(*args: str) -> str:
        done = subprocess.run(
            [godot, "--headless", "--path", str(tmp_path), *args],
            env=env,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=180,
        )
        return done.stdout + done.stderr

    run("--import")
    output = run("--script", "res://check.gd")

    assert "SCRIPT ERROR" not in output and "Parse Error" not in output, output
    cases = [line.split(" ", 1)[1] for line in output.splitlines() if line.startswith("CASE ")]
    page = "https://github.com/bebabinlarsson-blip/Godot-MCP/releases/tag/v5.1.0"
    assert cases == [page] + ["none"] * 7, output
    assert "CHILDREN 0" in output, "a headless editor must not start the request"
    assert output.count("MCP | update check failed") == 1, output


def test_the_plugin_has_no_install_path_and_no_package_index_fallback() -> None:
    addon = ROOT / "addons" / "godot_ai"
    for name in ("plugin.gd", "godot_mcp_dock.gd", "utils/update_manager.gd"):
        source = (addon / name).read_text(encoding="utf-8")
        for gone in ("start_install", "install_downloaded_update", "update_requested", "hi-godot"):
            assert gone not in source, (name, gone)
    configurator = (addon / "client_configurator.gd").read_text(encoding="utf-8")
    assert '"godot-ai==' not in configurator
