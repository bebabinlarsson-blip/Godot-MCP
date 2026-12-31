@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")
const _TYPES := {
	"bool": [RenderingServer.GLOBAL_VAR_TYPE_BOOL, TYPE_BOOL, false],
	"int": [RenderingServer.GLOBAL_VAR_TYPE_INT, TYPE_INT, 0],
	"float": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, TYPE_FLOAT, 0.0],
	"color": [RenderingServer.GLOBAL_VAR_TYPE_COLOR, TYPE_COLOR, Color(1, 1, 1, 1)],
	"vec2": [RenderingServer.GLOBAL_VAR_TYPE_VEC2, TYPE_VECTOR2, Vector2.ZERO],
	"vec3": [RenderingServer.GLOBAL_VAR_TYPE_VEC3, TYPE_VECTOR3, Vector3.ZERO],
	"vec4": [RenderingServer.GLOBAL_VAR_TYPE_VEC4, TYPE_VECTOR4, Vector4.ZERO],
}
const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Global Shader Parameters via RenderingServer and ProjectSettings.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func list_globals(_params: Dictionary) -> Dictionary:
	var names: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var globals: Array = []

	for g_name in names:
		var g_type := RenderingServer.global_shader_parameter_get_type(g_name)
		var g_val = RenderingServer.global_shader_parameter_get(g_name)
		globals.append({
			"name": g_name,
			"type": g_type,
			"value": str(g_val)
		})

	return {
		"success": true,
		"count": globals.size(),
		"parameters": globals
	}


func set_global(params: Dictionary) -> Dictionary:
	var g_name: String = params.get("name", "")
	if g_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "name is required")

	if not RenderingServer.global_shader_parameter_get_list().has(StringName(g_name)):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Global shader parameter not found: %s" % g_name)
	var val = params.get("value")
	var g_type := RenderingServer.global_shader_parameter_get_type(g_name)
	var final_val = val
	for spec: Array in _TYPES.values():
		if spec[0] == g_type:
			final_val = NodeHandler._coerce_value(val, spec[1])
			if typeof(final_val) != spec[1]:
				return ErrorCodes.make(ErrorCodes.WRONG_TYPE,
					"'%s' is %s; got %s" % [g_name, type_string(spec[1]), JSON.stringify(val)])

	RenderingServer.global_shader_parameter_set(g_name, final_val)
	return {
		"success": true,
		"name": g_name,
		"type": g_type
	}


func add_global(params: Dictionary) -> Dictionary:
	var g_name: String = params.get("name", "")
	if g_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "name is required")

	var type_str: String = params.get("type", "float").to_lower()
	var val = params.get("value")

	if not _TYPES.has(type_str):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE,
			"Unknown type '%s'. Use one of: %s" % [type_str, ", ".join(_TYPES.keys())])
	var param_type: RenderingServer.GlobalShaderParameterType = _TYPES[type_str][0]
	var default_val: Variant = _TYPES[type_str][2]
	if val != null:
		default_val = NodeHandler._coerce_value(val, _TYPES[type_str][1])
		if typeof(default_val) != _TYPES[type_str][1]:
			return ErrorCodes.make(ErrorCodes.WRONG_TYPE,
				"value does not fit type '%s': %s" % [type_str, JSON.stringify(val)])
	RenderingServer.global_shader_parameter_add(g_name, param_type, default_val)

	# Store in ProjectSettings for persistence
	var setting_name := "shader_globals/" + g_name
	ProjectSettings.set_setting(setting_name, {
		"type": type_str,
		"value": default_val
	})
	ProjectSettings.save()

	return {
		"success": true,
		"name": g_name,
		"type": type_str,
		"value": str(default_val)
	}


func remove_global(params: Dictionary) -> Dictionary:
	var g_name: String = params.get("name", "")
	if g_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "name is required")

	RenderingServer.global_shader_parameter_remove(g_name)

	var setting_name := "shader_globals/" + g_name
	if ProjectSettings.has_setting(setting_name):
		ProjectSettings.set_setting(setting_name, null)
		ProjectSettings.save()

	return {
		"success": true,
		"name": g_name
	}
