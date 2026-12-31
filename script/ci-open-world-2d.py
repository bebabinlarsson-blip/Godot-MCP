#!/usr/bin/env python3
"""Open both addons in a disposable Godot 2D exploration project."""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

from fastmcp import Client
from fastmcp.client.transports import StreamableHttpTransport

from godot_ai.transport.capability import read_capabilities


def _run(command: list[str], env: dict[str, str], timeout: int, label: str) -> str:
    result = subprocess.run(
        command,
        env=env,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )
    output = result.stdout + result.stderr
    if result.returncode:
        raise RuntimeError(f"{label} exited {result.returncode}:\n{output[-12000:]}")
    if "SCRIPT ERROR:" in output or "Parse Error" in output:
        raise RuntimeError(f"{label} reported a GDScript error:\n{output[-12000:]}")
    return output


def _resolve_godot(executable: str) -> str:
    """Resolve setup-godot's path, including Windows' extensionless launcher."""
    for candidate in (
        executable,
        os.environ.get("GODOT_BIN", ""),
        os.environ.get("GODOT4_BIN", ""),
        os.environ.get("GODOT", ""),
        os.environ.get("GODOT4", ""),
    ):
        if not candidate:
            continue
        resolved = shutil.which(candidate)
        if resolved:
            return resolved
        if Path(candidate).is_file():
            return str(Path(candidate))
    raise FileNotFoundError(
        "Godot was not found; set GODOT_BIN or let setup-godot provide GODOT/GODOT4"
    )


def _wait_for_server(capability_dir: Path, timeout: float, editor=None) -> str | None:
    """Wait for the backend, prove it enforces Bearer auth, return its capability."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if editor is not None and editor.poll() is not None:
            return None
        record = read_capabilities(8000, capability_dir)
        if record is not None:
            status_url = "http://127.0.0.1:8000/godot-ai/status"
            try:
                urllib.request.urlopen(status_url, timeout=1).close()
            except urllib.error.HTTPError as exc:
                rejected = exc.code == 401
                exc.close()
                if rejected:
                    request = urllib.request.Request(
                        status_url, headers={"Authorization": f"Bearer {record.http}"}
                    )
                    try:
                        with urllib.request.urlopen(request, timeout=1) as response:
                            if json.load(response).get("name") == "godot-ai":
                                return record.http
                    except (OSError, ValueError):
                        pass
            except OSError:
                pass
        time.sleep(0.25)
    return None


async def _list_tool_names(auth_token: str) -> list[str]:
    transport = StreamableHttpTransport(
        "http://127.0.0.1:8000/mcp",
        headers={"Authorization": f"Bearer {auth_token}"},
    )
    async with Client(transport, timeout=15, init_timeout=15) as client:
        return [tool.name for tool in await client.list_tools()]


def _wait_for_core_tools(auth_token: str, timeout: float) -> list[str] | None:
    """Wait until the MCP server advertises every always-on core tool."""
    required = {
        "session_activate",
        "editor_state",
        "scene_get_hierarchy",
        "node_get_properties",
    }
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            names = asyncio.run(_list_tool_names(auth_token))
            if required.issubset(names):
                return names
        except Exception:  # noqa: BLE001 - server still starting
            pass
        time.sleep(0.25)
    return None


async def _request_editor_quit(auth_token: str) -> None:
    """Close the editor through MCP so its plugin-owned server shuts down too."""
    transport = StreamableHttpTransport(
        "http://127.0.0.1:8000/mcp",
        headers={"Authorization": f"Bearer {auth_token}"},
    )
    async with Client(transport, timeout=15, init_timeout=15) as client:
        deadline = time.monotonic() + 20
        while True:
            sessions = await client.call_tool("session_manage", {"op": "list"})
            payload = sessions.structured_content or sessions.data or {}
            if int(payload.get("count", 0)) > 0:
                break
            if time.monotonic() >= deadline:
                raise RuntimeError("Godot editor never registered an MCP session")
            await asyncio.sleep(0.25)
        result = await client.call_tool("editor_manage", {"op": "quit"})
        payload = result.structured_content or result.data or {}
        if payload.get("status") != "quitting":
            raise RuntimeError(f"editor_manage(quit) returned an unexpected result: {payload}")


def _wait_for_ports_to_close(ports: tuple[int, ...], timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        listening = False
        for port in ports:
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=0.25):
                    listening = True
                    break
            except OSError:
                continue
        if not listening:
            return True
        time.sleep(0.25)
    return False


def _terminate_editor_tree(editor: subprocess.Popen) -> None:
    """Stop Godot and any plugin-owned backend descendant after startup failure."""
    if os.name == "nt":
        try:
            subprocess.run(
                ["taskkill", "/PID", str(editor.pid), "/T", "/F"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
                timeout=15,
            )
        except (OSError, subprocess.TimeoutExpired):
            if editor.poll() is None:
                editor.kill()
    elif editor.poll() is None:
        editor.terminate()
    try:
        editor.wait(timeout=10)
    except subprocess.TimeoutExpired:
        editor.kill()
        editor.wait()


def _stop_editor(editor: subprocess.Popen, stdout_log, auth_token: str | None = None) -> None:
    """Gracefully close Godot, then reap its process tree if shutdown fails."""
    try:
        if editor.poll() is None:
            if auth_token:
                asyncio.run(_request_editor_quit(auth_token))
            # On Windows the plugin proves which server is its own before stopping it.
            # That is several PowerShell calls, each a few seconds on a busy runner.
            editor.wait(timeout=60)
    except Exception as error:
        print(f"Editor did not close by itself: {error!r}", flush=True)
        _terminate_editor_tree(editor)
    finally:
        stdout_log.close()


def _editor_output(editor_stdout_log: Path, editor_log: Path) -> str:
    output = editor_stdout_log.read_text(encoding="utf-8", errors="replace")
    if editor_log.exists():
        output += editor_log.read_text(encoding="utf-8", errors="replace")
    return output


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", nargs="?", default="godot", help="Godot executable")
    args = parser.parse_args()
    godot = _resolve_godot(args.godot)

    repo_root = Path(__file__).resolve().parent.parent
    fixture = repo_root / "tests/fixtures/open_world_2d"
    with tempfile.TemporaryDirectory(prefix="godot-mcp-open-world-") as temp:
        project = Path(temp) / "project"
        shutil.copytree(fixture, project)
        addons_dir = project / "addons"
        addons_dir.mkdir()
        for addon_name in ("godot_ai",):
            source = repo_root / "addons" / addon_name
            target = addons_dir / addon_name
            try:
                target.symlink_to(source, target_is_directory=True)
            except OSError:
                shutil.copytree(source, target, ignore=shutil.ignore_patterns("*.uid"))

        env = os.environ.copy()
        capability_dir = Path(temp) / "capabilities"
        if os.name == "nt":
            env["LOCALAPPDATA"] = str(Path(temp) / "local-app-data")
            capability_dir = Path(temp) / "local-app-data" / "godot-ai" / "capabilities"
        else:
            env["GODOT_AI_CAPABILITY_DIR"] = str(capability_dir)
        env.update(
            {
                "GODOT_AI_ALLOW_HEADLESS": "1",
                "GODOT_AI_DISABLE_TELEMETRY": "true",
                "GODOT_AI_MODE": "dev",
                "GODOT_AI_STARTUP_TRACE": "true",
                "GODOT_AI_VENV_PYTHON": sys.executable,
            }
        )
        editor_log = Path(temp) / "editor.log"
        game_log = Path(temp) / "game.log"
        editor_stdout_log = Path(temp) / "editor-stdout.log"
        editor_stdout = editor_stdout_log.open("w", encoding="utf-8")
        editor = subprocess.Popen(
            [
                godot,
                "--headless",
                "--editor",
                "--path",
                str(project),
                "--log-file",
                str(editor_log),
            ],
            env=env,
            stdout=editor_stdout,
            stderr=subprocess.STDOUT,
        )
        auth_token = _wait_for_server(capability_dir, 90, editor)
        if auth_token is None:
            _stop_editor(editor, editor_stdout, auth_token)
            output = _editor_output(editor_stdout_log, editor_log)
            raise RuntimeError(
                "Godot Core did not start its authenticated local MCP status endpoint:\n"
                + output[-12000:]
            )
        available_tools = _wait_for_core_tools(auth_token, 30)
        if available_tools is None:
            _stop_editor(editor, editor_stdout, auth_token)
            output = _editor_output(editor_stdout_log, editor_log)
            raise RuntimeError(
                "The MCP gateway did not advertise its required core tools:\n" + output[-12000:]
            )
        _stop_editor(editor, editor_stdout, auth_token)
        if not _wait_for_ports_to_close((8000, 9500), 10):
            raise RuntimeError(
                "Godot exited, but its plugin-owned server kept ports 8000/9500 open:\n"
                + _editor_output(editor_stdout_log, editor_log)[-12000:]
            )
        editor_output = _editor_output(editor_stdout_log, editor_log)
        if "SCRIPT ERROR:" in editor_output or "Parse Error" in editor_output:
            raise RuntimeError(
                "Godot editor reported a GDScript error while loading the addons:\n"
                + editor_output[-12000:]
            )
        if "plugin loaded" not in editor_output.lower():
            raise RuntimeError(
                "Godot MCP Core did not report plugin startup:\n" + editor_output[-12000:]
            )

        game_output = _run(
            [
                godot,
                "--headless",
                "--path",
                str(project),
                "--quit-after",
                "30",
                "--log-file",
                str(game_log),
            ],
            env,
            timeout=60,
            label="Open-world game smoke",
        )
        if game_log.exists():
            game_output += game_log.read_text(encoding="utf-8", errors="replace")
        if "OPEN_WORLD_2D_READY" not in game_output:
            raise RuntimeError("Open-world scene did not reach _ready():\n" + game_output[-12000:])

    print(
        "PASS: both editor addons loaded, MCP core tools were advertised, "
        "and the open-world 2D scene started"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
