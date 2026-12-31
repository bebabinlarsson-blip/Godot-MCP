@tool
class_name McpToolCatalog
extends RefCounted

## Mirror of src/godot_ai/tools/domains.py — drives the dock's Tools tab
## so the UI can render checkboxes, tool counts, and tooltips without
## round-tripping to a running server.
##
## DOMAINS is generated: run `python script/generate-tool-catalog.py` after
## changing tools. tests/unit/test_tool_domains.py fails when this file and
## the real tool registration differ.
##
## The four core tools are always registered and cannot be excluded — they
## render as a single grayed-out "Core" row in the UI. Each non-core domain
## now exposes one or two named verbs plus a single rolled-up
## `<domain>_manage` tool.

const CORE_TOOLS := [
	"editor_state",
	"node_get_properties",
	"scene_get_hierarchy",
	"session_activate",
]

## Non-core tools that live in a NON-excludable domain (only `session`
## today), so they appear in no DOMAINS row yet are always registered.
## Counted alongside CORE_TOOLS so the dock's totals match the real
## server surface.
const ALWAYS_ON_TOOLS := [
	"session_manage",
]

## Ordered list of user-toggleable domains. Each entry:
##   id:    matches the name passed to `--exclude-domains`
##   label: human-friendly display
##   count: number of NON-CORE tools in this domain
##   tools: flat list of tool names registered by this domain (non-core only)
##   about: one sentence shown as the row's description
const DOMAINS := [
	{"id": "editor", "label": "Editor", "count": 4, "tools": ["editor_manage", "editor_reload_plugin", "editor_screenshot", "logs_read"], "about": "The Godot editor itself: selection, undo, editor settings, plugins, running GDScript, calling any engine object, and the editor's own UI."},
	{"id": "scene", "label": "Scene", "count": 3, "tools": ["scene_manage", "scene_open", "scene_save"], "about": "Scene files: create, save as, list open scenes, place many instances, diagnose problems."},
	{"id": "node", "label": "Node", "count": 4, "tools": ["node_create", "node_find", "node_manage", "node_set_property"], "about": "Nodes in the edited scene (children, move, transform, groups, methods) and their signal connections."},
	{"id": "project", "label": "Project", "count": 2, "tools": ["project_manage", "project_run"], "about": "Project settings, main scene, autoload singletons and translations."},
	{"id": "script", "label": "Script", "count": 4, "tools": ["script_attach", "script_create", "script_manage", "script_patch"], "about": "Read, search and check GDScript files, and look up engine classes."},
	{"id": "resource", "label": "Resource", "count": 1, "tools": ["resource_manage"], "about": "Resource files (.tres): find, create, assign; environments, collision shapes, noise, gradients and curves; background loading."},
	{"id": "filesystem", "label": "Filesystem", "count": 1, "tools": ["filesystem_manage"], "about": "Project files under res://: read, write, move, delete, search, import, and download free assets."},
	{"id": "input_map", "label": "Input map", "count": 1, "tools": ["input_map_manage"], "about": "The project's input actions, and the keys, mouse and gamepad buttons bound to them."},
	{"id": "game", "label": "Game", "count": 1, "tools": ["game_manage"], "about": "The RUNNING game: inspect its nodes and UI, press keys, move the mouse, pause, step frames and run playtests. The game has to be running."},
	{"id": "testing", "label": "Tests", "count": 1, "tools": ["test_run"], "about": "Run the project's GDScript test suites."},
	{"id": "batch", "label": "Batch", "count": 1, "tools": ["batch_execute"], "about": "Run several editor commands in one call."},
	{"id": "ui", "label": "UI", "count": 1, "tools": ["ui_manage"], "about": "Control-node user interfaces: layout, ready-made screens, themes and fonts."},
	{"id": "animation", "label": "Animation", "count": 2, "tools": ["animation_create", "animation_manage"], "about": "AnimationPlayer clips, sprite-sheet animation, AnimationTree, tweens and skeletons."},
	{"id": "material", "label": "Material", "count": 1, "tools": ["material_manage"], "about": "Materials and textures: create, edit, assign."},
	{"id": "particle", "label": "Particle", "count": 1, "tools": ["particle_manage"], "about": "2D and 3D GPU/CPU particle effects, with presets."},
	{"id": "camera", "label": "Camera", "count": 1, "tools": ["camera_manage"], "about": "2D and 3D cameras, SubViewports, split screen, XR rigs and movie recording."},
	{"id": "audio", "label": "Audio", "count": 1, "tools": ["audio_manage"], "about": "Audio players, buses, bus effects and generated sound effects."},
	{"id": "gameplay", "label": "Gameplay", "count": 1, "tools": ["gameplay_manage"], "about": "Ready-made game systems written into the project: player characters, state machines, dialogue and save games."},
	{"id": "tilemap", "label": "Tilemap", "count": 1, "tools": ["tilemap_manage"], "about": "TileMapLayer cells, TileSet resources and 3D GridMaps."},
	{"id": "navigation", "label": "Navigation", "count": 1, "tools": ["navigation_manage"], "about": "Navigation regions, agents, links, obstacles and path queries."},
	{"id": "custom", "label": "Custom", "count": 1, "tools": ["custom_manage"], "about": "Tools that addons in the open project have registered themselves."},
	{"id": "shader", "label": "Shader", "count": 1, "tools": ["shader_manage"], "about": "Shader files, visual shaders, global shader parameters and compute shaders."},
	{"id": "physics", "label": "Physics", "count": 1, "tools": ["physics_manage"], "about": "Collision shapes, bodies, joints, sensors, ray and shape queries, and layer names, in 2D and 3D."},
	{"id": "export", "label": "Export", "count": 1, "tools": ["export_manage"], "about": "Build the project from its export presets, PCK files and headless runs."},
	{"id": "path", "label": "Path", "count": 1, "tools": ["path_manage"], "about": "Path2D/Path3D nodes and the curves they follow."},
	{"id": "mesh", "label": "Mesh", "count": 1, "tools": ["mesh_manage"], "about": "3D meshes, primitives, CSG shapes and 2D polygon geometry."},
	{"id": "rendering", "label": "Rendering", "count": 1, "tools": ["rendering_manage"], "about": "Lights, sky, fog, post effects, decals, global illumination and occluders."},
	{"id": "system", "label": "System", "count": 1, "tools": ["system_manage"], "about": "Window and display, OS and time, memory and render statistics, config files, JSON and hashing."},
	{"id": "network", "label": "Network", "count": 1, "tools": ["network_manage"], "about": "HTTP requests, sockets and high-level multiplayer."},
	{"id": "sprite", "label": "Sprite", "count": 1, "tools": ["sprite_manage"], "about": "Animated sprites, MultiMesh, Line2D, parallax and canvas layers."},
]


## Whether `id` is a real, excludable domain in this plugin version. Used to
## drop stale names (e.g. a domain removed since the setting was written) so
## they never reach the server's `--exclude-domains`, whose `parse_exclude_list`
## hard-fails on unknown names.
static func is_excludable_domain(id: String) -> bool:
	for d in DOMAINS:
		if d["id"] == id:
			return true
	return false


## Total tool count when no domains are excluded. Used for the "Enabled: N / M"
## readout in the Tools tab without looping the catalog on every repaint.
static func total_tool_count() -> int:
	var n := CORE_TOOLS.size() + ALWAYS_ON_TOOLS.size()
	for d in DOMAINS:
		n += int(d["count"])
	return n


## Tool count remaining after excluding the given set of domain ids.
static func enabled_tool_count(excluded: PackedStringArray) -> int:
	var n := CORE_TOOLS.size() + ALWAYS_ON_TOOLS.size()
	for d in DOMAINS:
		if excluded.find(d["id"]) == -1:
			n += int(d["count"])
	return n


## Canonical comma-separated string for a set of domain ids — sorted and
## deduplicated so two equivalent settings (entered in different orders)
## hash to the same EditorSetting value. Matches `excluded_domains()` in
## client_configurator.gd.
static func canonical(excluded: PackedStringArray) -> String:
	var seen := PackedStringArray()
	for e in excluded:
		var t := e.strip_edges()
		if not t.is_empty() and seen.find(t) == -1:
			seen.append(t)
	seen.sort()
	return ",".join(seen)
