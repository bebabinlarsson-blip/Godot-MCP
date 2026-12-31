#!/usr/bin/env python3
"""Fresh-install rehearsal: add-on ZIP into an empty project, headless editor, one MCP session.

    python script/rehearse_fresh_install.py --godot <godot.exe> --zip <zip> --wheel <whl>
    python script/rehearse_fresh_install.py --godot <godot.exe> --release v5.1.0

With --zip/--wheel the release wheel URL does not exist yet, so the temp copy of the
add-on is patched to install the local wheel. Unproven then: downloading that URL.
With --release nothing is patched. Needs `fastmcp` (the dev venv) and `uvx` on PATH.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

REPO = "https://github.com/bebabinlarsson-blip/Godot-MCP"


def wait_for(what: str, ready, timeout: float) -> None:
    end = time.monotonic() + timeout
    while not ready():
        if time.monotonic() > end:
            raise SystemExit(f"FAIL: timed out waiting for {what}")
        time.sleep(0.5)
    print(f"ok: {what}")


def listening(port: int) -> bool:
    with socket.socket() as probe:
        probe.settimeout(1)
        return probe.connect_ex(("127.0.0.1", port)) == 0


def processes_under(root: Path) -> list[int]:
    """PIDs whose command line names the temp root: only processes this run started."""
    if os.name == "nt":
        query = (
            "Get-CimInstance Win32_Process | ForEach-Object "
            '{ "$($_.ProcessId) $($_.ExecutablePath) $($_.CommandLine)" }'
        )
        command = ["powershell", "-NoProfile", "-Command", query]
    else:
        command = ["ps", "-eo", "pid=,args="]
    listing = subprocess.run(command, capture_output=True, text=True, errors="replace").stdout
    needle = root.name.lower()  # unique mkdtemp name, immune to slash and 8.3 spelling
    return [int(line.split()[0]) for line in listing.splitlines() if needle in line.lower()]


async def session(entry: dict, env: dict, project: Path) -> None:
    from fastmcp import Client
    from fastmcp.client.transports import StdioTransport

    transport = StdioTransport(entry["command"], entry["args"], env=env, keep_alive=False)
    async with Client(transport, timeout=600) as client:
        calls = [
            ("editor_state", {}),
            ("scene_manage", {"op": "create", "params": {"path": "res://rehearsal.tscn"}}),
            ("node_create", {"type": "Node3D", "name": "Rehearsed"}),
            ("scene_save", {}),
        ]
        for name, arguments in calls:
            # The editor session registers shortly after the server port opens.
            for attempt in range(30):
                try:
                    result = await client.call_tool(name, arguments)
                    break
                except Exception:
                    if attempt == 29 or name != "editor_state":
                        raise
                    await asyncio.sleep(2)
            print(f"ok: {name} {str(result.data)[:100]}")
        scene = project / "rehearsal.tscn"
        if not scene.is_file() or 'name="Rehearsed"' not in scene.read_text(encoding="utf-8"):
            raise SystemExit("FAIL: saved scene on disk lacks the created node")
        print("ok: scene on disk has the node")
        await client.call_tool("editor_manage", {"op": "quit"})
        print("ok: quit requested")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--zip", type=Path)
    parser.add_argument("--wheel", type=Path)
    parser.add_argument("--release", help="tag such as v5.1.0; downloads both assets")
    parser.add_argument("--http-port", type=int, default=18341)
    parser.add_argument("--ws-port", type=int, default=19541)
    args = parser.parse_args()
    if bool(args.release) == bool(args.zip and args.wheel):
        parser.error("give either --release, or both --zip and --wheel")
    for port in (args.http_port, args.ws_port):
        if listening(port):
            raise SystemExit(f"FAIL: port {port} is already in use")
    uvx = shutil.which("uvx")
    if uvx is None:
        raise SystemExit("FAIL: uvx is not on PATH")

    root = Path(tempfile.mkdtemp(prefix="godot-ai-rehearsal-")).resolve()
    editor = None
    try:
        if args.release:
            version = args.release.removeprefix("v")
            names = (f"godot-mcp-v{version}.zip", f"godot_ai-{version}-py3-none-any.whl")
            args.zip, args.wheel = (root / name for name in names)
            for path in (args.zip, args.wheel):
                url = f"{REPO}/releases/download/{args.release}/{path.name}"
                urllib.request.urlretrieve(url, path)
                print(f"ok: downloaded {url}")

        project = root / "project"
        project.mkdir()
        with zipfile.ZipFile(args.zip) as archive:
            archive.extractall(project)
        addon = project / "addons" / "godot_ai"
        cfg = (addon / "plugin.cfg").read_text(encoding="utf-8")
        version = re.search(r'version="([^"+]+)', cfg).group(1)
        expected = f"godot_ai-{version}-py3-none-any.whl"
        if args.wheel.name != expected:
            raise SystemExit(f"FAIL: add-on {version} asks for {expected}, got {args.wheel.name}")
        if not args.release:
            wheel = Path(shutil.copy(args.wheel, root / expected)).as_posix()
            configurator = addon / "client_configurator.gd"
            source = configurator.read_text(encoding="utf-8")
            patched, count = re.subn(
                r'return \(\s*"'
                + re.escape(REPO)
                + r"/releases/download/.*?\) % \[pinned, pinned\]",
                lambda _: f'return "{wheel}"',
                source,
                flags=re.S,
            )
            if count != 1:
                raise SystemExit("FAIL: release wheel URL not found in client_configurator.gd")
            configurator.write_text(patched, encoding="utf-8")
            print("substituted: temp add-on installs the local wheel (release URL unproven)")

        project_file = project / "project.godot"
        base = 'config_version=5\n\n[application]\nconfig/name="rehearsal"\n'
        project_file.write_text(base, encoding="utf-8")

        env = dict(os.environ)
        for name in (
            "HOME",
            "USERPROFILE",
            "APPDATA",
            "LOCALAPPDATA",
            "CLAUDE_CONFIG_DIR",
            "CODEX_HOME",
            "XDG_CONFIG_HOME",
            "XDG_DATA_HOME",
            "XDG_CACHE_HOME",
        ):
            env[name] = str(root / "home" / name.lower())
            Path(env[name]).mkdir(parents=True)
        ## Unset, as on a new PC: the plugin ignores it for its own server, and the AI
        ## app must find the packages that server already downloaded.
        env.pop("UV_CACHE_DIR", None)
        env.pop("GODOT_AI_VENV_PYTHON", None)
        env.pop("PYTHONPATH", None)
        env["GODOT_AI_ALLOW_HEADLESS"] = "1"
        # A real `claude` on PATH is left out so Configure writes the isolated JSON file.
        path = [
            p for p in env["PATH"].split(os.pathsep) if p and not shutil.which("claude", path=p)
        ]
        env["PATH"] = os.pathsep.join([str(Path(uvx).parent), *path])

        # What a machine with Claude Code has. The plugin connects it by itself
        # (README, Install step 5); nothing here presses Connect.
        config = Path(env["CLAUDE_CONFIG_DIR"]) / ".claude.json"
        config.write_text("{}", encoding="utf-8")

        godot = args.godot.resolve()
        if any((godot.parent / marker).exists() for marker in ("_sc_", "._sc_")):
            godot = Path(shutil.copy(godot, root / godot.name))
        head = subprocess.run([godot, "--version"], capture_output=True, text=True, env=env)
        minor = ".".join(head.stdout.split(".")[:2])
        settings = (
            Path(env["APPDATA"]) / "Godot"
            if os.name == "nt"
            else Path(env["XDG_CONFIG_HOME"]) / "godot"
        )
        if sys.platform == "darwin":
            settings = Path(env["HOME"]) / "Library" / "Application Support" / "Godot"
        settings.mkdir(parents=True, exist_ok=True)
        (settings / f"editor_settings-{minor}.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            f"godot_ai/http_port = {args.http_port}\ngodot_ai/ws_port = {args.ws_port}\n",
            encoding="utf-8",
        )
        print(f"Godot {head.stdout.strip()}, add-on {version}, root {root}")

        log_path = root / "editor.log"
        with log_path.open("w", encoding="utf-8") as log:
            command = [godot, "--headless", "--path", project]
            subprocess.run([*command, "--import"], env=env, stdout=log, stderr=log, timeout=300)
            project_file.write_text(
                base + "\n[editor_plugins]\nenabled=PackedStringArray("
                '"res://addons/godot_ai/plugin.cfg")\n',
                encoding="utf-8",
            )
            editor = subprocess.Popen([*command, "--editor"], env=env, stdout=log, stderr=log)
            wait_for("server listening", lambda: listening(args.http_port), 600)
            wait_for(
                "Claude Code connected by the plugin",
                lambda: "godot-ai" in config.read_text(encoding="utf-8"),
                180,
            )
            entry = json.loads(config.read_text(encoding="utf-8"))["mcpServers"]["godot-ai"]
            print("attach command:", entry["command"], " ".join(entry["args"]))
            asyncio.run(session(entry, env, project))
            wait_for("editor exit", lambda: editor.poll() is not None, 60)
        errors = re.findall(r"(?:SCRIPT ERROR|Parse Error).*", log_path.read_text(errors="replace"))
        if errors:
            raise SystemExit("FAIL: script errors in the editor log: " + "; ".join(errors[:5]))
        print("ok: no script errors in the editor log")
        wait_for(
            "ports closed and no process left",
            lambda: (
                not listening(args.http_port)
                and not listening(args.ws_port)
                and not processes_under(root)
            ),
            120,
        )

        # uv caches one file per project page it asked an index for.
        uv_cache = Path(env["LOCALAPPDATA"], "uv", "cache")
        if os.name != "nt":
            uv_cache = Path(env["XDG_CACHE_HOME"], "uv")
        queried = {p.stem for p in uv_cache.glob("simple-v*/**/*.rkyv")}
        if "fastmcp" not in queried:
            raise SystemExit("FAIL: cannot read uv's index cache, PyPI check proves nothing")
        if queried & {"godot-ai", "godot_ai"}:
            raise SystemExit("FAIL: uv asked PyPI for the upstream `godot-ai` package")
        print(f"ok: PyPI asked for {len(queried)} dependencies, never for godot-ai")
        print("PASS")
    except BaseException:
        log_path = root / "editor.log"
        if log_path.is_file():
            print("--- editor log tail ---")
            print("\n".join(log_path.read_text(errors="replace").splitlines()[-40:]))
        raise
    finally:
        if editor is not None and editor.poll() is None:
            editor.kill()
        for pid in processes_under(root):
            if pid != os.getpid():
                try:
                    os.kill(pid, 9)
                except OSError:
                    pass
        time.sleep(1)
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    main()
