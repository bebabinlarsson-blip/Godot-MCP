"""Handler functions routing HTTP and networking commands
to the connected Godot runtime.
"""

from __future__ import annotations

import asyncio
from typing import Any
from urllib.parse import urlsplit

from godot_ai.handlers._readiness import require_writable_async
from godot_ai.runtime.direct import DirectRuntime


async def http_scaffold_http_request(
    runtime: DirectRuntime,
    parent_path: str = "",
    name: str = "HTTPRequest",
    timeout: float = 30.0,
) -> dict[str, Any]:
    """Scaffold an HTTPRequest node into the scene tree."""
    await require_writable_async(runtime)
    params: dict[str, Any] = {
        "parent_path": parent_path,
        "name": name,
        "timeout": timeout,
    }
    return await runtime.send_command("http_scaffold_http_request", params, timeout=10.0)


async def _dead_local_port(url: str) -> str:
    """Name the loopback ``host:port`` in ``url`` if nothing listens there, else "".

    Godot's HTTPRequest does not notice a refused connection on Windows and waits
    out its whole timeout. Loopback only: a remote host may just be slow.
    """
    try:
        parts = urlsplit(url)
        host, port = parts.hostname, parts.port
    except ValueError:
        return ""
    if parts.scheme not in ("http", "https") or host not in ("localhost", "127.0.0.1", "::1"):
        return ""
    port = port or (443 if parts.scheme == "https" else 80)
    try:
        ## Happy eyeballs: "localhost" may be ::1 first with the server on IPv4 only.
        _, writer = await asyncio.wait_for(
            asyncio.open_connection(host, port, happy_eyeballs_delay=0.05), timeout=1.0
        )
    except (OSError, TimeoutError):
        return f"{host}:{port}"
    writer.close()
    return ""


async def http_send_request(
    runtime: DirectRuntime,
    url: str,
    method: str = "GET",
    headers: list[str] | None = None,
    body: str = "",
    timeout: float = 10.0,
) -> dict[str, Any]:
    """Execute an in-engine HTTP request via Godot's HTTPRequest node."""
    params: dict[str, Any] = {
        "url": url,
        "method": method,
        "headers": headers or [],
        "body": body,
        "timeout": timeout,
    }
    if dead := await _dead_local_port(url):
        ## Same shape as Godot's own answer; 2 is HTTPRequest.RESULT_CANT_CONNECT.
        return {
            "success": False,
            "result_code": 2,
            "status_code": 0,
            "response_length": 0,
            "body": "",
            "header_count": 0,
            "error": f"Nothing is listening on {dead}.",
        }
    return await runtime.send_command("http_send_request", params, timeout=timeout + 5.0)


async def http_download_file(
    runtime: DirectRuntime,
    url: str,
    target_path: str,
    timeout: float = 30.0,
) -> dict[str, Any]:
    """Download a remote file into the project virtual filesystem."""
    await require_writable_async(runtime)
    params: dict[str, Any] = {
        "url": url,
        "target_path": target_path,
        "timeout": timeout,
    }
    if dead := await _dead_local_port(url):
        return {
            "success": False,
            "status_code": 0,
            "target_path": target_path,
            "undoable": False,
            "reason": f"Nothing is listening on {dead}; no file was written.",
        }
    return await runtime.send_command("http_download_file", params, timeout=timeout + 5.0)
