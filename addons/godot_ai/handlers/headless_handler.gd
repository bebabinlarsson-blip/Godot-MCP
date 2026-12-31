@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles headless execution, CLI commands, scripts, scenes, and engine introspection.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func get_engine_info(params: Dictionary = {}) -> Dictionary:
	var v_info := Engine.get_version_info()
	return {
		"success": true,
		"version": Engine.get_version_info(),
		"version_string": "%d.%d.%d.%s" % [v_info.major, v_info.minor, v_info.patch, v_info.status],
		"executable_path": OS.get_executable_path(),
		"cmdline_args": OS.get_cmdline_args(),
		"is_editor": Engine.is_editor_hint(),
		"platform": OS.get_name(),
		"headless_supported": true
	}


func run_script(params: Dictionary) -> Dictionary:
	var script_path: String = params.get("script_path", "")
	var script_path_err = McpPathValidator.read_error(script_path, "script_path")
	if script_path_err != null:
		return script_path_err
	var inline_code: String = params.get("inline_code", "")
	if script_path.is_empty() == inline_code.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Provide either script_path or inline_code")
	if script_path.is_empty():
		# `--script` needs a file. A bare snippet becomes the body of _init().
		if not inline_code.contains("extends "):
			inline_code = "extends SceneTree\nfunc _init() -> void:\n\t%s\n\tquit()\n" % inline_code.replace("\n", "\n\t")
		script_path = "user://godot_ai_inline_script.gd"
		var file := FileAccess.open(script_path, FileAccess.WRITE)
		if file == null:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not write the temporary script")
		file.store_string(inline_code)
		file.close()
		script_path = ProjectSettings.globalize_path(script_path)
	elif not FileAccess.file_exists(script_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Script not found: %s" % script_path)
	return _run_godot_deferred(
		_connection, params, PackedStringArray(["--script", script_path]),
		float(params.get("timeout_sec", 60.0)), {"script_path": params.get("script_path", "")}
	)


func run_headless_scene(params: Dictionary) -> Dictionary:
	var scene_path: String = params.get("scene_path", "")
	var scene_path_err = McpPathValidator.read_error(scene_path, "scene_path")
	if scene_path_err != null:
		return scene_path_err
	if not ResourceLoader.exists(scene_path, "PackedScene"):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Scene not found: %s" % scene_path)
	return _run_godot_deferred(
		_connection, params,
		PackedStringArray([scene_path, "--quit-after", str(int(params.get("quit_after_frames", 60)))]),
		float(params.get("timeout_sec", 60.0)), {"scene_path": scene_path}
	)
