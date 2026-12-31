# Updates

Part of the Godot AI agent guide — see [AGENTS.md](../AGENTS.md) for the always-loaded rules.

## The plugin does not update itself

This fork has no release signing key, so it cannot install an update in an
authenticated way. The plugin therefore only **tells the user** that a newer
release exists. It never downloads, extracts, or installs anything, and it never
offers upstream's (`hi-godot/godot-ai`) plugin.

`addons/godot_ai/utils/update_manager.gd` does the check:

1. It reads
   `https://api.github.com/repos/bebabinlarsson-blip/Godot-MCP/releases/latest`.
2. It accepts a release that is not a draft or prerelease, has a `vX.Y.Z` tag
   newer than the installed version, and links to a release page of this
   repository.
3. The dock then shows "Version X.Y.Z is available" and an **Open release page**
   button, which opens that page in the browser (`OS.shell_open`).

The check does not run in a headless editor or in a development checkout. It is
asynchronous, so it does not delay start-up. A failed or offline check prints one
`MCP | update check failed` line and shows nothing.

To update, a user closes the editor, downloads `godot-mcp-vX.Y.Z.zip` from the
release page, replaces `addons/godot_ai/` with its contents, and reopens the
project.

`tests/unit/test_update_check.py` covers the accepted and rejected responses,
the headless skip, the single log line, and the absence of any install path.
Its headless cases need `GODOT_BIN`.

## Where the server package comes from

For plugin version 5 and later, the `uvx` commands the plugin writes install the
server from this fork's release wheel
(`.../releases/download/vX.Y.Z/godot_ai-X.Y.Z-py3-none-any.whl`). The `godot-ai`
package on PyPI belongs to upstream and is never requested; Python dependencies
still come from PyPI. See [client-configuration.md](client-configuration.md).

## No install path

The signed updater that upstream ships (verifier, installer, activation runner,
release tooling and the v3 migration bridge) was removed: without a signing key
of this fork's own, none of it could run. `prepare_for_update_reload()` in
`plugin.gd` stays because ordinary plugin reload uses it.

Installing from the editor again would need a signing key owned by this fork,
its public half embedded in the plugin, release assets signed in a protected
environment, and verification of signature, identity, hashes and inventory
before and after the swap, with a backup. Do not add an install path that skips
verification.
