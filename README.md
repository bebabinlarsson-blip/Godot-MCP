<div align="center">

# Godot MCP

Let your AI app work inside the Godot editor: build scenes, write scripts, run the game and look at the result.

[![Godot](https://img.shields.io/badge/Godot-4.7+-478CBF?style=flat&logo=godotengine&logoColor=white&labelColor=333A41)](https://godotengine.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=flat&labelColor=333A41)](LICENSE)

<img src="docs/hero.png" alt="Godot MCP banner" width="100%">

</div>

Free, open source, and local: the server only listens on your own computer. No account and no Node.js.

## Install

1. Install [uv](https://docs.astral.sh/uv/getting-started/installation/). It downloads everything else the server needs, the first time it starts.
2. Download **godot-mcp-v5.1.0.zip** from the [latest release](https://github.com/bebabinlarsson-blip/Godot-MCP/releases/latest) and extract it into your Godot project folder, next to `project.godot`. You now have `addons/godot_ai/`.
3. Open the project in Godot. Go to **Project > Project Settings > Plugins** and enable **Godot MCP Core**.
4. The **Godot MCP** tab appears beside the Inspector. Wait for **Ready for your AI app**. The first start downloads the server and can take a minute.
5. The AI apps found on your computer are connected automatically. If yours shows no **Connected**, press **Connect** next to it.
6. Restart your AI app once, keep Godot open, and ask: *"Which scene is open in Godot?"*

It can set up Claude Code, Claude Desktop, Codex, Cursor, VS Code, Cline, Windsurf, Antigravity, Zed and more. If Godot cannot write an app's settings file, the tab shows the text to paste in by hand.

To stop it from connecting apps by itself, turn off **Settings > Connect AI apps automatically** in the tab.

**Updating:** close Godot, delete `addons/godot_ai/`, extract the new ZIP, open the project again.

## Which Godot versions

| Godot | State |
|---|---|
| 4.8 stable | Every published operation is run against it before a release. |
| 4.9 | Only a development build exists (4.9-dev1). Every published operation is run against that build. Later 4.9 builds may change things. |
| 4.7 | Oldest supported version. Every published operation is run against it before a release. |

## What it can do

48 tools: 19 single-purpose tools and 29 grouped tools with 437 operations. [docs/TOOLS.md](docs/TOOLS.md) lists them all.

- **Scenes and nodes:** build a whole node tree in one call, edit any property, connect signals. Edits to the open scene go through Godot's own undo.
- **Scripts:** write, patch, attach and check GDScript, and look up engine classes.
- **2D:** sprites, tile maps and tile sets, parallax, cameras, collision.
- **3D:** meshes, materials, lights, environments, GridMaps, collision, navigation.
- **Everything around it:** animation, particles, shaders, audio, UI and themes, input map, translations, import settings, export.
- **Play and look:** run the game, press keys for an exact number of physics ticks, read the running game's nodes, and take screenshots.
- **Project assets:** download a file or ZIP from a link, or pick from a short list of free CC0 packs.

Some AI apps only accept a limited number of tools. Switch off the groups you do not need in the **Tools** part of the tab.

## Without a window (headless)

The plugin stays off in a headless editor unless you allow it, so that builds and CI are not affected:

```bash
# Linux and macOS
GODOT_AI_ALLOW_HEADLESS=1 godot --headless --editor --path my-project
```

```powershell
# Windows
$env:GODOT_AI_ALLOW_HEADLESS = "1"
godot --headless --editor --path my-project
```

Enable the plugin once in the editor first, or add this to `project.godot`:

```ini
[editor_plugins]

enabled=PackedStringArray("res://addons/godot_ai/plugin.cfg")
```

Games started from a headless editor are headless too. Editing, scripts, running and playing the game, tests and exports work.
Tools that need a picture or the graphics card return the error `RENDERER_REQUIRED` at once: screenshots, viewport capture, movie recording and compute shaders.

To get pictures with nothing on your screen, start Godot off-screen instead of with `--headless`:

```powershell
# Windows: a separate desktop that is never shown
uvx --from https://github.com/bebabinlarsson-blip/Godot-MCP/releases/download/v5.1.0/godot_ai-5.1.0-py3-none-any.whl godot-ai offscreen C:\path\to\godot.exe --editor --path my-project
```

```bash
# Linux
xvfb-run godot --editor --path my-project
```

More in [docs/headless.md](docs/headless.md).

## If something does not work

- **The status is not green:** the line under it says what is wrong. **Settings > Restart server** and **Reload plugin** are in the same tab.
- **Another program uses port 8000 or 9500:** change the port under **Settings > Ports**. The plugin never closes another program. See [docs/port-conflicts.md](docs/port-conflicts.md).
- **A call failed:** the **Log** part of the tab lists every call. The error text says what to change.
- **The AI app does not see any tools:** restart it, and check that Godot is open with the project.

## Security

The server accepts connections from your own computer only, needs a secret that is new for every start, and refuses requests that come from web pages. Opening it to your own network is possible under **Settings > Allow other computers**, and is off by default. The AI can run code in your project, so use it with projects and AI apps you trust, and keep your project in version control.

No usage data is sent unless you turn it on yourself. See [docs/TELEMETRY.md](docs/TELEMETRY.md).

## Coming from version 5.0

- Update as above. On the first start the plugin rewrites the AI app entry it created for 5.0, unless **Connect AI apps automatically** is off; then press **Connect**. Restart your AI app once.
- The old tool names still work, but AI apps now see a shorter list. [The table of old and new names](docs/TOOLS.md#names-from-version-50-and-older) also lists the few operations that were removed.
- The remote connection for ChatGPT on the web is gone. Codex and other apps on your computer are not affected.
- [CHANGELOG.md](CHANGELOG.md) has the rest.

## Development

[AGENTS.md](AGENTS.md) describes the repository, and [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) how to contribute.

## Credits and license

Project credits: [Ghosty (@ghostySRC)](https://github.com/ghostySRC) and [Bebabin (@bebabinlarsson-blip)](https://github.com/bebabinlarsson-blip). [MIT License](LICENSE).
