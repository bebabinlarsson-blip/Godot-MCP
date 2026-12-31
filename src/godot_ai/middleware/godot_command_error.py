"""Preserve structured Godot command errors in MCP tool responses."""

from __future__ import annotations

from typing import Any

from fastmcp.server.middleware import CallNext, Middleware, MiddlewareContext
from mcp.types import CallToolRequestParams, TextContent

from godot_ai.fastmcp_compat import ToolResult
from godot_ai.godot_client.client import GodotCommandError


class GodotCommandErrorToolResult(ToolResult):
    """ToolResult that marks the MCP response as an error."""

    def __init__(
        self,
        content: Any = None,
        structured_content: dict[str, Any] | None = None,
        meta: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(content, structured_content, meta, is_error=True)


class PreserveGodotCommandErrorData(Middleware):
    async def on_call_tool(
        self,
        context: MiddlewareContext[CallToolRequestParams],
        call_next: CallNext[CallToolRequestParams, ToolResult],
    ) -> ToolResult:
        try:
            return await call_next(context)
        except GodotCommandError as exc:
            error_payload: dict[str, Any] = exc.to_payload()
            return GodotCommandErrorToolResult(
                content=[TextContent(type="text", text=str(exc))],
                structured_content={"error": error_payload},
            )
