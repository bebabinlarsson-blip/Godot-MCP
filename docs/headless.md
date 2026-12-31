# Godot without a window

Three ways to run the editor for an AI app:

| | Window on screen | Pictures | Start it with |
|---|---|---|---|
| Normal | yes | yes | `godot --editor --path <project>` |
| Off-screen | no | yes | Windows: `godot-ai offscreen <godot> --editor --path <project>`<br>Linux: `xvfb-run <godot> --editor --path <project>` |
| Headless | no | no | `GODOT_AI_ALLOW_HEADLESS=1 <godot> --headless --editor --path <project>` |

The AI app connects the same way in all three.

## Headless

- The plugin does nothing in a headless editor without `GODOT_AI_ALLOW_HEADLESS=1`, so imports and exports in CI stay as they were.
- `project_run` starts the game headless as well. Input, `game_eval`, game nodes, logs and playtests work. Input is timed in physics ticks, not in drawn frames.
- These need a renderer and return `RENDERER_REQUIRED` immediately:
  - `editor_screenshot`
  - `camera_manage`: `capture_viewport`, `configure_movie_writer`
  - `shader_manage`: `compute_device_info`, `compute_run`
- `export_manage` starts a separate headless Godot, so it behaves the same everywhere. Export templates must be installed.

## Off-screen on Windows

`godot-ai offscreen` starts Godot on its own Windows desktop, which is never shown. The windows of the editor and of the games it starts cannot appear on your screen or take focus. It uses the graphics card and needs no administrator rights. The command stays running until Godot closes.

Without a source checkout, run it through uv:

```powershell
uvx --from <wheel address from the release> godot-ai offscreen C:\path\to\godot.exe --editor --path C:\path\to\project
```

To close the editor again, ask the AI app to call `editor_manage` with `{"op": "quit"}`.
