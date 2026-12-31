"""The out-of-request list_changed broadcast must reach a real MCP client.

Fakes cannot catch this: MCP 2 builds a new ``ServerSession`` per request, so
tracking the session object silently delivered nothing.
"""

from __future__ import annotations

import asyncio
import gc

import pytest
from fastmcp import Client, FastMCP

from godot_ai.middleware.track_mcp_sessions import TrackMcpSessions
from godot_ai.services.custom_tool_service import CustomToolService


@pytest.fixture
def service(monkeypatch: pytest.MonkeyPatch) -> CustomToolService:
    monkeypatch.setattr(CustomToolService, "_instance", None)
    return CustomToolService.get_instance()


def _server() -> FastMCP:
    mcp = FastMCP("list-changed")
    mcp.add_middleware(TrackMcpSessions())
    return mcp


async def test_handshake_client_receives_list_changed(service: CustomToolService) -> None:
    received = asyncio.Event()

    async def on_message(message) -> None:
        if type(message).__name__ == "ToolListChangedNotification":
            received.set()

    async with Client(_server(), mode="legacy", message_handler=on_message) as client:
        await client.list_tools()
        gc.collect()
        await service.notify_tools_change()
        await asyncio.wait_for(received.wait(), 5)


async def test_modern_listener_receives_list_changed(service: CustomToolService) -> None:
    async with Client(_server()) as client:
        async with client.listen(tools_list_changed=True) as subscription:
            await client.list_tools()
            await service.notify_tools_change()
            event = await asyncio.wait_for(anext(aiter(subscription)), 5)

    assert type(event).__name__ == "ToolsListChanged"
