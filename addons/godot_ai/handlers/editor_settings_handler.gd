@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")
const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles editor persistent configuration via EditorSettings and EditorPaths.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func get_setting(params: Dictionary) -> Dictionary:
	var setting_name: String = params.get("setting_name", "")
	if setting_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "setting_name is required")

	var settings := EditorInterface.get_editor_settings()
	if settings == null:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "EditorSettings not available")

	if not settings.has_setting(setting_name):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Setting not found: %s" % setting_name)

	return {
		"success": true,
		"setting_name": setting_name,
		"value": settings.get_setting(setting_name)
	}


func set_setting(params: Dictionary) -> Dictionary:
	var setting_name: String = params.get("setting_name", "")
	if setting_name.is_empty() or not params.has("value"):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "setting_name and value are required")

	var settings := EditorInterface.get_editor_settings()
	if settings == null:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "EditorSettings not available")

	var current = settings.get_setting(setting_name) if settings.has_setting(setting_name) else null
	var typed := NodeHandler.coerce_setting(setting_name, params["value"], current)
	if typed.has("error"):
		return typed.error
	settings.set_setting(setting_name, typed.value)
	return {
		"success": true,
		"setting_name": setting_name,
		"value": params["value"]
	}


func list_settings(params: Dictionary) -> Dictionary:
	var prefix: String = params.get("prefix", "")
	var settings := EditorInterface.get_editor_settings()
	if settings == null:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "EditorSettings not available")

	var matching_keys: Array = []
	for p in settings.get_property_list():
		var pname: String = p.get("name", "")
		if prefix.is_empty() or pname.begins_with(prefix):
			matching_keys.append(pname)

	return {
		"success": true,
		"prefix": prefix,
		"settings_count": matching_keys.size(),
		"settings": matching_keys.slice(0, 100)
	}


func get_editor_paths(params: Dictionary) -> Dictionary:
	var paths := EditorInterface.get_editor_paths()
	if paths == null:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "EditorPaths not available")

	return {
		"success": true,
		"config_dir": paths.get_config_dir(),
		"data_dir": paths.get_data_dir(),
		"cache_dir": paths.get_cache_dir(),
		"self_contained": paths.is_self_contained()
	}
