# Contributing to Godot AI

AI assistants working in this repository should read the shared guide in
[AGENTS.md](../AGENTS.md). Client-specific files should point there instead of
duplicating general repo guidance.

## Development Setup

**macOS / Linux:**

```bash
git clone https://github.com/bebabinlarsson-blip/Godot-MCP.git
cd Godot-MCP
script/setup-dev             # creates .venv, installs deps, installs git hooks
source .venv/bin/activate
```

**Windows (PowerShell):**

```powershell
git clone https://github.com/bebabinlarsson-blip/Godot-MCP.git
cd Godot-MCP
.\script\setup-dev.ps1       # creates .venv, installs deps, installs git hooks
.venv\Scripts\Activate.ps1
```

> **No Godot project ships with the repository.** Create one and link
> `addons/godot_ai` into it: see "Editor project" in [AGENTS.md](../AGENTS.md).
> To test every tool against a real editor, run
> `GODOT_BIN=/path/to/godot python script/live-sweep`.

> **One-time per clone:** `setup-dev` installs a `post-checkout` git hook
> (from `script/githooks/`) into `.git/hooks/`. The hook auto-builds the plugin
> link on every `git worktree add` and `git checkout <branch>`, so every
> future worktree of this clone gets a working link automatically. You only
> need to run `setup-dev` once per clone.

## Testing

### Python tests

```bash
pytest -v                    # unit + integration tests
ruff check src/ tests/       # lint
ruff format src/ tests/      # format
```

### Godot-side tests

GDScript test suites run inside the connected editor via MCP:

```
test_run                     # run all suites
test_run suite=scene         # run one suite
test_manage op=results_get   # review last results
```

See [testing.md](testing.md) for how to write suites and the full
`McpTestSuite` API reference.

### CI regression range helper

When CI starts failing, identify the regression window (last green → first red):

```bash
script/ci-find-regression-range bebabinlarsson-blip/Godot-MCP ci.yml main
```

If your local clone has a valid `origin` GitHub remote, you can omit `owner/repo`:

```bash
script/ci-find-regression-range
```

### Update check tests

For changes to `update_manager.gd` or plugin disable/enable, run
`tests/unit/test_update_check.py` with `GODOT_BIN` set. The behaviour is
specified in [self-update.md](self-update.md).

## Dev Server with Auto-Reload

For Python-side changes without restarting Godot:

```bash
script/serve-this-worktree
```

This is an externally owned auto-reload server. The Godot AI Dock deliberately
does not kill or restart it. In a development checkout the Dock can separately
start/restart/stop only the lifecycle's exact managed child; when an external
server owns the port it displays **External Server Running** and leaves control
with the launching terminal.

## PR Workflow

1. Branch off `main`
2. Keep tests and lint clean
3. Add tests for new behavior — both Python and Godot-side when crossing the plugin boundary

```bash
git checkout -b feature/my-feature
pytest -v && ruff check src/ tests/
git push -u origin feature/my-feature
gh pr create
```
