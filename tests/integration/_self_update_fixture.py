from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Callable

import psutil
import pytest

ROOT = Path(__file__).resolve().parents[2]
PLUGIN_ROOT = ROOT / "addons" / "godot_ai"

POST_UPDATE_STATUS_FILE = "_test_post_update_status.json"
POST_UPDATE_TOOL_PROBE_FILE = "_test_post_update_tool_probe.done"
INITIAL_EDITOR_RECEIPT = "_test_initial_editor.json"
RESTARTED_EDITOR_RECEIPT = "_test_restarted_editor.json"


def _path_is_file(path: Path) -> bool:
    try:
        return path.is_file()
    except OSError:
        return False


def _is_windows() -> bool:
    """Host check isolated so tests can fake Windows without patching ``os.name``.

    ``os.name`` is the real ``os`` module attribute. Patching it on Linux makes
    ``pathlib.Path`` construct ``WindowsPath`` and crashes the pytest session
    (``NotImplementedError`` during report/cache writes).
    """
    return os.name == "nt"


def _windows_godot_fallbacks(name: str) -> Path | None:
    """Resolve ``GODOT_BIN=godot`` on Windows CI.

    chickensoft ``setup-godot`` adds ``~/bin`` to PATH and hard-links the
    real ``Godot_v*_win64.exe`` as an *extensionless* ``godot`` alias, then
    exports ``GODOT`` / ``GODOT4`` to that path. Git Bash can invoke
    ``godot``; ``shutil.which("godot")`` does not (PATHEXT is ``.exe``-only).
    Skipping would hide a missing engine (#917); failing without this
    lookup fails CI even when the engine is present.
    """
    names = [name]
    if not name.lower().endswith(".exe"):
        names.append(f"{name}.exe")

    for candidate in names:
        found = shutil.which(candidate)
        if found is not None:
            path = Path(found)
            if _path_is_file(path):
                return path

    # shutil.which skips extensionless files; walk PATH for the alias.
    for directory in os.environ.get("PATH", "").split(os.pathsep):
        if not directory:
            continue
        folder = Path(directory)
        for candidate in names:
            hit = folder / candidate
            if _path_is_file(hit):
                return hit

    if name.lower() not in {"godot", "godot.exe"}:
        return None

    for key in ("GODOT", "GODOT4"):
        raw = os.environ.get(key, "")
        if not raw:
            continue
        env_path = Path(raw)
        if _path_is_file(env_path):
            return env_path
        exe = env_path.parent / "godot.exe"
        if _path_is_file(exe):
            return exe

    home = Path.home()
    for hit in (home / "bin" / "godot.exe", home / "bin" / "godot"):
        if _path_is_file(hit):
            return hit
    install = home / "godot"
    if install.is_dir():
        matches = sorted(install.rglob("Godot_v*.exe"))
        if matches:
            return matches[0]
    return None


def godot_bin_or_skip() -> str:
    godot_bin = os.environ.get("GODOT_BIN", "")
    if not godot_bin:
        pytest.skip("GODOT_BIN is not set; skipping Godot self-update integration test")
    candidate = Path(godot_bin).expanduser()
    if _path_is_file(candidate) or candidate.is_absolute() or "/" in godot_bin or "\\" in godot_bin:
        resolved = candidate if _path_is_file(candidate) else None
    else:
        found = shutil.which(godot_bin)
        resolved = Path(found) if found is not None else None
        if (resolved is None or not _path_is_file(resolved)) and _is_windows():
            resolved = _windows_godot_fallbacks(godot_bin)
    if resolved is None or not _path_is_file(resolved):
        # CI sets GODOT_BIN=godot. Skipping here would make pytest exit 0
        # with zero tests run and hide a missing engine (#917).
        pytest.fail(f"GODOT_BIN does not resolve to an executable: {godot_bin}")
    return str(resolved)


def read_editor_receipts(project_dir: Path) -> tuple[dict, dict]:
    """The pid/display receipts the drivers write before and after a restart."""
    initial = json.loads((project_dir / INITIAL_EDITOR_RECEIPT).read_text(encoding="utf-8"))
    restarted = json.loads((project_dir / RESTARTED_EDITOR_RECEIPT).read_text(encoding="utf-8"))
    return initial, restarted


def _godot_log_path(project_dir: Path, phase: str) -> Path:
    return project_dir.parent / f".{project_dir.name}-{phase}.log"


def _diagnostic_reports() -> set[Path]:
    if sys.platform != "darwin":
        return set()
    return set((Path.home() / "Library" / "Logs" / "DiagnosticReports").glob("Godot*.ips"))


def run_godot_editor(
    project_dir: Path,
    godot_bin: str,
    *,
    allow_headless: bool,
    headless: bool = True,
    timeout: int = 90,
    environment: dict[str, str] | None = None,
    live_probe: Callable[[], None] | None = None,
    probe_ready_file: str = POST_UPDATE_STATUS_FILE,
    probe_done_file: str = POST_UPDATE_TOOL_PROBE_FILE,
    phase: str = "editor",
    expected_exit_code: int = 0,
    restart_completion_file: str | None = None,
    require_same_editor: bool = False,
) -> str:
    env = os.environ.copy()
    if allow_headless:
        env["GODOT_AI_ALLOW_HEADLESS"] = "1"
    else:
        env.pop("GODOT_AI_ALLOW_HEADLESS", None)
    if environment is not None:
        env.update(environment)
    command = [godot_bin]
    if headless:
        # EditorInterface.restart_editor forwards the explicit display/audio
        # driver options, but not the --headless shorthand (Godot 4.7). Without
        # these, the replacement unexpectedly needs a desktop/GPU on CI.
        command.extend(["--display-driver", "headless", "--audio-driver", "Dummy"])
    command.extend(
        [
            "--path",
            str(project_dir),
            "--editor",
            "--log-file",
            str(_godot_log_path(project_dir, phase)),
        ]
    )
    # MERGE stderr into stdout at the kernel level so the captured `output`
    # is a single chronologically-ordered stream. `capture_output=True` would
    # produce SEPARATE stdout/stderr buffers; concatenating them yields an
    # "all-stdout-then-all-stderr" string with no time-ordering. The window
    # markers below (`MCP | update coordinator disabling old plugin`,
    # `MCP | plugin loaded`) are stdout-only, so a marker-bracketed window
    # against an unmerged buffer can never see stderr-routed parse errors
    # like `SCRIPT ERROR: Parse Error` (emitted via `OS::print_error`). The
    # forward regression test in `test_self_update_upgrade_paths.py` would
    # then silently pass while a reverted-to-two-phase runner shipped parse
    # errors. Same reason existing CI scripts (.github/workflows/ci.yml)
    # use `> log 2>&1`. Do not change without also fixing those scans.
    capture_path = project_dir.parent / f".{project_dir.name}-{phase}-combined.log"
    deadline = time.monotonic() + timeout
    next_progress = time.monotonic() + 15
    probe_ran = False
    crash_reports = _diagnostic_reports
    crash_baseline = crash_reports()
    failure: BaseException | None = None
    with capture_path.open("w+", encoding="utf-8") as capture:
        proc = subprocess.Popen(
            command,
            cwd=ROOT,
            env=env,
            text=True,
            stdout=capture,
            stderr=subprocess.STDOUT,
        )
        _godot_log_path(project_dir, f"{phase}-pid").write_text(f"{proc.pid}\n", encoding="utf-8")
        print(
            f"SELF_UPDATE_HARNESS | {project_dir.name}/{phase}: started editor pid={proc.pid}",
            flush=True,
        )
        try:
            editor_created = psutil.Process(proc.pid).create_time() if require_same_editor else None
            completion_path = (
                project_dir / restart_completion_file
                if restart_completion_file is not None
                else None
            )
            while proc.poll() is None or (
                completion_path is not None and not completion_path.is_file()
            ):
                if (
                    live_probe is not None
                    and not probe_ran
                    and (project_dir / probe_ready_file).is_file()
                ):
                    if require_same_editor:
                        assert proc.poll() is None, "the initial editor exited before the probe"
                        initial, activated = read_editor_receipts(project_dir)
                        assert initial["pid"] == activated["pid"] == proc.pid, (initial, activated)
                        assert psutil.Process(proc.pid).create_time() == editor_created
                    live_probe()
                    if require_same_editor:
                        assert proc.poll() is None, "the initial editor exited during the probe"
                        assert psutil.Process(proc.pid).create_time() == editor_created
                        (project_dir / "_test_editor_process_identity.json").write_text(
                            json.dumps(
                                {
                                    "pid": proc.pid,
                                    "create_time": editor_created,
                                    "alive_after_authenticated_probe": True,
                                }
                            ),
                            encoding="utf-8",
                        )
                    (project_dir / probe_done_file).write_text(
                        "authenticated read/write probe passed\n", encoding="utf-8"
                    )
                    probe_ran = True
                now = time.monotonic()
                if now >= deadline:
                    raise subprocess.TimeoutExpired(command, timeout)
                if now >= next_progress:
                    state = "running" if proc.poll() is None else f"exited({proc.returncode})"
                    complete = completion_path.is_file() if completion_path else "n/a"
                    print(
                        f"SELF_UPDATE_HARNESS | {project_dir.name}/{phase}: "
                        f"initial editor {state}; authenticated_probe={probe_ran}; "
                        f"restart_complete={complete}; "
                        f"remaining={max(0, int(deadline - now))}s",
                        flush=True,
                    )
                    next_progress = now + 15
                time.sleep(0.05)
            if completion_path is not None:
                time.sleep(0.25)
            capture.flush()
            capture.seek(0)
            output = capture.read()
        except BaseException as exc:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
            capture.flush()
            capture.seek(0)
            output = capture.read()
            failure = exc
    restarted_log = project_dir / "_test_restarted_editor.log"
    if restarted_log.is_file():
        output += "\nSELF_UPDATE_HARNESS | replacement editor log:\n"
        output += restarted_log.read_text(encoding="utf-8", errors="replace")
    new_crashes = crash_reports() - crash_baseline
    assert not new_crashes, "Godot crash report(s) appeared during the isolated lane: " + ", ".join(
        map(str, sorted(new_crashes))
    )
    if failure is not None:
        raise AssertionError(f"{failure}\n{output}") from failure
    if live_probe is not None:
        assert probe_ran, output
    assert proc.returncode == expected_exit_code, (
        f"editor exit code {proc.returncode}, expected {expected_exit_code}\n{output}"
    )
    return output
