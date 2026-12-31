# Godot MCP Core

Connect AI assistants to a live Godot editor via the
[Model Context Protocol](https://modelcontextprotocol.io/introduction) (MCP).

Godot MCP Core is the editor-side component of
[Godot MCP](https://github.com/bebabinlarsson-blip/Godot-MCP). It bridges
Google Antigravity, Claude Code, Cursor, Windsurf, VS Code, OpenAI Codex, and
other MCP clients with your editor — inspect scenes, create nodes, modify
properties, run tests, evaluate GDScript, and more, all from a prompt.

## Quick Start

1. Copy this `addons/godot_ai/` folder into your project so it sits under
   `res://addons/`.
2. Enable the plugin: **Project > Project Settings > Plugins > Godot MCP Core**.
3. Install Python 3.11–3.14 and [uv](https://docs.astral.sh/uv/getting-started/installation/)
   (`uvx`) on the machine running Godot. Configure a supported local client
   from the Godot MCP dock, or follow the pinned client examples in the
   [repository README](https://github.com/bebabinlarsson-blip/Godot-MCP#quick-start-3-simple-steps).

The enabled plugin starts or adopts a compatible local Python server and connects
over WebSocket.

## Requirements

- **Godot:** 4.7 or newer
- **Python:** 3.11, 3.12, 3.13, or 3.14 with `uvx` available

## Documentation

Full documentation and source: [github.com/bebabinlarsson-blip/Godot-MCP](https://github.com/bebabinlarsson-blip/Godot-MCP)

## License

[MIT](LICENSE)

## Credits

Project credits: [Ghosty (@ghostySRC)](https://github.com/ghostySRC) and
[Bebabin (@bebabinlarsson-blip)](https://github.com/bebabinlarsson-blip).
