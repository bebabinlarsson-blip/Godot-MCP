# Releasing

Part of the Godot AI agent guide — see [AGENTS.md](../AGENTS.md) for the
always-loaded rules.

## How this fork releases

The fork has no signing key. A release is two unsigned assets on a GitHub
Release, and the plugin only announces it (see [self-update.md](self-update.md)).

1. Set the version (5.0.0 or later) in `pyproject.toml` and
   `addons/godot_ai/plugin.cfg`, add the `CHANGELOG.md` entry, and merge to
   `main`.
2. Publish a GitHub Release with the tag `vX.Y.Z` on a commit of `main`, not a
   draft and not a prerelease.
3. `.github/workflows/release-addon-bundle.yml` checks that the tag, both version
   fields and `main` agree, builds `godot-mcp-vX.Y.Z.zip` (the add-on) and
   `godot_ai-X.Y.Z-py3-none-any.whl` (the server), installs the ZIP headless in
   Godot 4.7 and 4.8, and attaches both assets. It refuses to replace an existing
   asset. To backfill a release, dispatch it with the `tag` input.
4. After the assets are attached, run the rehearsal with `--release` (below).

Nothing is published to PyPI: the `godot-ai` name there belongs to upstream.

## Fresh-install rehearsal

`script/rehearse_fresh_install.py` follows the Install section of the README.
It unzips the add-on into an empty temporary project, enables the plugin and
starts a headless editor with isolated HOME, APPDATA and client config folders
that look like a machine with Claude Code. The plugin must connect Claude Code
by itself. The script then connects through that exact `attach` command,
creates and saves a scene, checks the files, quits the editor and checks that
nothing is left running. It also checks that uv never looked up
`godot-ai` on a package index. It needs `fastmcp` (the dev environment) and
`uvx`, and downloads dependencies from PyPI into a temporary cache.

After publishing:

```bash
python script/rehearse_fresh_install.py --godot /path/to/godot --release vX.Y.Z
```

Before publishing, with locally built files:

```bash
python script/package_release.py --version X.Y.Z
python -m build --wheel --outdir dist/backend
python script/rehearse_fresh_install.py --godot /path/to/godot \
  --zip dist/godot-mcp-vX.Y.Z.zip \
  --wheel dist/backend/godot_ai-X.Y.Z-py3-none-any.whl
```

The local form patches the temporary copy of the add-on to install the local
wheel, so it does not prove that the release wheel URL resolves. Only the
`--release` form does.

### Recovering a stranded client mutation lock

Automatic Configure/Remove writes share one account-wide durable lock at
`OS.get_config_dir()/godot-ai/client_mutation.lock` (the error prints the exact
platform path). Each claim covers the mutation and its readback. If a timed-out
CLI mutation cannot prove that its process tree stopped, the lock survives
plugin reload, editor restart, and crashes, and later client mutation fails
closed.

Stop the relevant MCP client processes—or reboot—then explicitly remove the
**entire exact lock directory printed in the error** before retrying. Restarting
Godot alone is insufficient, and deleting only `owner.json` deliberately leaves
the deny marker in place.

## Required verification

Any change to the update check (`update_manager.gd`), plugin disable/enable or
client configuration must pass `tests/unit/test_update_check.py` with
`GODOT_BIN` set. Before a release, run the fresh-install rehearsal above.
