"""Run Godot with a real renderer but without a visible window (Windows).

``--headless`` has no renderer, so screenshots do not work there. This starts
the program on its own Windows desktop that is never switched to: its windows,
and those of the games it starts, cannot appear on screen or take focus.
No administrator rights are needed. On Linux, ``xvfb-run`` does the same job.
"""

from __future__ import annotations

import ctypes
import subprocess
import sys
from collections.abc import Sequence

DESKTOP_NAME = "GodotMcpOffscreen"
USAGE = "usage: godot-ai offscreen <godot executable> [godot arguments...]"

_GENERIC_ALL = 0x10000000
_INFINITE = 0xFFFFFFFF


def main(argv: Sequence[str]) -> int:
    if not argv or argv[0] in ("-h", "--help"):
        print(f"{USAGE}\n\n{__doc__}")
        return 0 if argv else 2
    if sys.platform != "win32":
        print(
            f"godot-ai offscreen is for Windows. Use: xvfb-run {subprocess.list2cmdline(argv)}",
            file=sys.stderr,
        )
        return 2
    return _run_on_hidden_desktop(argv)


def _run_on_hidden_desktop(argv: Sequence[str]) -> int:
    from ctypes import wintypes as w

    class StartupInfo(ctypes.Structure):
        _fields_ = [
            ("cb", w.DWORD),
            ("reserved", w.LPWSTR),
            ("desktop", w.LPWSTR),
            ("title", w.LPWSTR),
            ("position_size_flags", w.DWORD * 8),
            ("show_window", w.WORD),
            ("reserved_size", w.WORD),
            ("reserved_bytes", ctypes.c_void_p),
            ("std_handles", w.HANDLE * 3),
        ]

    class ProcessInfo(ctypes.Structure):
        _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    pointer = ctypes.c_void_p
    user32.CreateDesktopW.restype = w.HANDLE
    user32.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, pointer, w.DWORD, w.DWORD, pointer]
    kernel32.CreateProcessW.argtypes = [
        w.LPCWSTR, w.LPWSTR, pointer, pointer, w.BOOL,
        w.DWORD, pointer, w.LPCWSTR, pointer, pointer,
    ]  # fmt: skip
    kernel32.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
    kernel32.GetExitCodeProcess.argtypes = [w.HANDLE, pointer]

    # The desktop lives as long as this process or a program on it does.
    if not user32.CreateDesktopW(DESKTOP_NAME, None, None, 0, _GENERIC_ALL, None):
        raise ctypes.WinError(ctypes.get_last_error())
    startup = StartupInfo(cb=ctypes.sizeof(StartupInfo), desktop=f"WinSta0\\{DESKTOP_NAME}")
    process = ProcessInfo()
    command = ctypes.create_unicode_buffer(subprocess.list2cmdline(argv))
    if not kernel32.CreateProcessW(
        None, command, None, None, False, 0, None, None,
        ctypes.byref(startup), ctypes.byref(process),
    ):  # fmt: skip
        error = ctypes.get_last_error()
        print(f"Could not start {argv[0]}: {ctypes.FormatError(error)}", file=sys.stderr)
        return 1
    print(f"Running off screen, PID {process.pid}", flush=True)
    exit_code = w.DWORD()
    kernel32.WaitForSingleObject(process.process, _INFINITE)
    kernel32.GetExitCodeProcess(process.process, ctypes.byref(exit_code))
    return exit_code.value
