"""Keep pre-5.1 tool and op names working.

5.1 merged about 50 small tools into larger ones (``tools/consolidation.py``)
and removed duplicate op names. Agents, skills and saved prompts may still use
the old names, so a call is translated before anything else looks at it. Old
names are not listed in ``tools/list``.

The same middleware runs in the ``attach`` bridge, which has to know a tool's
current name before it can forward the call.
"""

from __future__ import annotations

from fastmcp.exceptions import ToolError
from fastmcp.server.middleware import CallNext, Middleware, MiddlewareContext
from mcp.types import CallToolRequestParams

from godot_ai.fastmcp_compat import ToolResult
from godot_ai.tools.consolidation import RemovedOperation, resolve_legacy_call


class ResolveLegacyToolNames(Middleware):
    def __init__(self, op_aliases: dict[str, dict[str, str]] | None = None) -> None:
        ## Live registry of the server; the bridge has none and leaves op
        ## aliases to the backend.
        self._op_aliases = op_aliases if op_aliases is not None else {}

    async def on_call_tool(
        self,
        context: MiddlewareContext[CallToolRequestParams],
        call_next: CallNext[CallToolRequestParams, ToolResult],
    ) -> ToolResult:
        message = context.message
        arguments = message.arguments
        if isinstance(arguments, dict):
            canonical = self._op_aliases.get(message.name, {}).get(str(arguments.get("op")))
            if canonical is not None:
                arguments = {**arguments, "op": canonical}
        try:
            name, resolved = resolve_legacy_call(message.name, arguments)
        except RemovedOperation as exc:
            raise ToolError(str(exc)) from exc
        if name != message.name or resolved is not message.arguments:
            message = message.model_copy(update={"name": name, "arguments": resolved})
            context = context.copy(message=message)
        return await call_next(context)
