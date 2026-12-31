"""`godot-ai offscreen` and the headless rules it belongs to."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

import pytest

from godot_ai import offscreen
from godot_ai.protocol.errors import ErrorCode

PLUGIN = Path(__file__).parents[2] / "addons" / "godot_ai"

_REPORT_DESKTOP = """
import ctypes, sys
u = ctypes.windll.user32
u.GetThreadDesktop.restype = ctypes.c_void_p
u.GetUserObjectInformationW.argtypes = [ctypes.c_void_p] + [ctypes.c_int, ctypes.c_void_p] * 2
b = ctypes.create_unicode_buffer(100)
desktop = u.GetThreadDesktop(ctypes.windll.kernel32.GetCurrentThreadId())
u.GetUserObjectInformationW(desktop, 2, b, 200, None)
open(sys.argv[1], "w").write(b.value)
sys.exit(7)
"""


@pytest.mark.skipif(sys.platform != "win32", reason="Windows desktops")
def test_program_runs_on_the_hidden_desktop_and_its_exit_code_is_returned(tmp_path: Path) -> None:
    script, report = tmp_path / "report.py", tmp_path / "name.txt"
    script.write_text(_REPORT_DESKTOP, encoding="utf-8")
    assert offscreen.main([sys.executable, str(script), str(report)]) == 7
    assert report.read_text(encoding="utf-8") == offscreen.DESKTOP_NAME


@pytest.mark.skipif(sys.platform != "win32", reason="Windows desktops")
def test_missing_program_is_reported(capsys: pytest.CaptureFixture[str]) -> None:
    assert offscreen.main(["no-such-godot.exe"]) == 1
    assert "Could not start no-such-godot.exe" in capsys.readouterr().err


def test_no_arguments_prints_usage(capsys: pytest.CaptureFixture[str]) -> None:
    assert offscreen.main([]) == 2
    assert offscreen.USAGE in capsys.readouterr().out


def test_cli_routes_to_offscreen() -> None:
    result = subprocess.run(
        [sys.executable, "-m", "godot_ai", "offscreen", "--help"], capture_output=True, text=True
    )
    assert result.returncode == 0
    assert offscreen.USAGE in result.stdout


def test_renderer_commands_are_registered_and_refused_with_their_own_code() -> None:
    dispatcher = (PLUGIN / "dispatcher.gd").read_text(encoding="utf-8")
    plugin = (PLUGIN / "plugin.gd").read_text(encoding="utf-8")
    block = re.search(r"const RENDERER_COMMANDS := \[(.*?)\]", dispatcher, re.S)
    assert block
    commands = re.findall(r'"(\w+)"', block.group(1))
    assert commands
    for command in commands:
        assert f'register_lazy("{command}"' in plugin
    assert f"ErrorCodes.{ErrorCode.RENDERER_REQUIRED}" in dispatcher
