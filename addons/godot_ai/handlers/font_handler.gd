@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles fonts, SystemFont, FontVariation, and LabelSettings.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_system_font(params: Dictionary) -> Dictionary:
	var font_names: Array = params.get("font_names", ["Sans-Serif"])
	var italic: bool = params.get("italic", false)
	var weight: int = int(params.get("weight", 400))
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	var font := SystemFont.new()
	var names_packed := PackedStringArray()
	for n in font_names:
		names_packed.append(str(n))
	font.font_names = names_packed
	font.font_italic = italic
	font.font_weight = weight

	if not save_path.is_empty():
		var err := ResourceSaver.save(font, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save SystemFont to: %s" % save_path)

	return {
		"success": true,
		"font_names": font_names,
		"italic": italic,
		"weight": weight,
		"save_path": save_path
	}


func create_font_variation(params: Dictionary) -> Dictionary:
	var base_font_path: String = params.get("base_font_path", "")
	base_font_path = McpPathValidator.as_res(base_font_path)
	var base_font_path_err = McpPathValidator.read_error(base_font_path, "base_font_path")
	if base_font_path_err != null:
		return base_font_path_err
	var variation_embolden: float = float(params.get("variation_embolden", 0.0))
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	if base_font_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "base_font_path is required")

	if not ResourceLoader.exists(base_font_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Base font file not found: %s" % base_font_path)

	var base_font = load(base_font_path)
	if not base_font is Font:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource is not a Font: %s" % base_font_path)

	var variation := FontVariation.new()
	variation.base_font = base_font
	variation.variation_embolden = variation_embolden

	if not save_path.is_empty():
		var err := ResourceSaver.save(variation, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save FontVariation to: %s" % save_path)

	return {
		"success": true,
		"base_font": base_font_path,
		"variation_embolden": variation_embolden,
		"save_path": save_path
	}


func create_label_settings(params: Dictionary) -> Dictionary:
	var font_path: String = params.get("font_path", "")
	font_path = McpPathValidator.as_res(font_path)
	var font_path_err = McpPathValidator.resource_error(font_path, "font_path", "Font")
	if font_path_err != null:
		return font_path_err
	var font_size: int = int(params.get("font_size", 16))
	var font_color_str: String = params.get("font_color", "#ffffff")
	var outline_size: int = int(params.get("outline_size", 0))
	var outline_color_str: String = params.get("outline_color", "#000000")
	var shadow_size: int = int(params.get("shadow_size", 0))
	var shadow_color_str: String = params.get("shadow_color", "#000000")
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = Color.from_string(font_color_str, Color.WHITE)
	settings.outline_size = outline_size
	settings.outline_color = Color.from_string(outline_color_str, Color.BLACK)
	settings.shadow_size = shadow_size
	settings.shadow_color = Color.from_string(shadow_color_str, Color.BLACK)

	if not font_path.is_empty():
		if ResourceLoader.exists(font_path):
			var font_res = load(font_path)
			if font_res is Font:
				settings.font = font_res

	if not save_path.is_empty():
		var err := ResourceSaver.save(settings, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save LabelSettings to: %s" % save_path)

	return {
		"success": true,
		"font_size": font_size,
		"save_path": save_path
	}


func get_font_info(params: Dictionary) -> Dictionary:
	var font_path: String = params.get("font_path", "")
	font_path = McpPathValidator.as_res(font_path)
	var font_path_err = McpPathValidator.resource_error(font_path, "font_path", "Font")
	if font_path_err != null:
		return font_path_err
	if font_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "font_path is required")

	if not ResourceLoader.exists(font_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Font file not found: %s" % font_path)

	var res = load(font_path)
	if not res is Font:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource is not a Font: %s" % font_path)

	var font: Font = res
	return {
		"success": true,
		"font_path": font_path,
		"class": font.get_class(),
		"is_system_font": font is SystemFont,
		"is_variation": font is FontVariation
	}
