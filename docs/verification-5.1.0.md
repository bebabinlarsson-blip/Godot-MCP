# What was verified for 5.1.0

These runs were made on one Windows 11 PC (RTX 2060) on 31 December 2026, on the
tree that became 5.1.0. The live sweep and the Python tests ran on the final code.
Some files changed after the other runs. Nothing was shown on screen: editors ran with
`--headless` or through `godot-ai offscreen`.

| Check | Godot 4.7 | Godot 4.8 | Godot 4.9-dev1 |
| --- | --- | --- | --- |
| Live sweep, headless | 726 calls, 0 failed | 726 calls, 0 failed | 726 calls, 0 failed |
| Renderer ops, offscreen | passed, see note 1 | passed | passed |
| Renderer ops, headless (`RENDERER_REQUIRED`) | passed | passed | passed |
| Handler tests and the other CI editor steps | passed | passed | passed |
| Fresh install rehearsal (local ZIP and wheel) | passed | passed | passed |
| Fresh install driven by the real Claude Code 2.1.358 | not run | connected and built a scene | passed, including a clean close |
| Upgrade from the published 5.0.45 | not run | passed, see note 2 | not run |

Python tests (not tied to a Godot version): 2288 passed, 31 skipped, without the
editor tests. The sweep calls all 456 published operations. Godot 4.6 refuses the plugin and leaves the project unchanged.

The renderer ops are `editor_screenshot` (viewport and game), `capture_viewport`,
`configure_movie_writer`, `compute_device_info` and `compute_run`. The pictures
showed the test scene on all three versions. `capture_viewport` saves the whole
editor window, not only the 3D view.

1. On 4.7, `compute_run` called right after `compute_create` made a new folder
   answers `EDITOR_NOT_READY`. The same call three seconds later succeeds.
2. The fresh plugin started its server, updated the client entry and answered
   tool calls. With a 5.0.45 server still running, the dock asks to replace it.
   The published 5.0.45 cannot start its own server on this PC, so its client
   entry was written by the old configure code. The replace prompt appears only
   when the new version is 5.1.0 or higher.

## Not tested

- Linux, macOS and Android exports.
- Undo and redo in a visible editor.
- A local live sweep on Linux or macOS. It was run locally on Windows only; CI runs it
  on Linux.
- macOS and Linux editors with a renderer, and `godot-ai offscreen` there
  (it uses a Windows hidden desktop).
- The download from the release page. This page was written before publishing, so
  the fresh installs above used locally built release files.
- Upgrade from 5.0.45 on 4.7 and 4.9-dev1.
- Recording a movie with the movie writer. Only its configuration was run.
