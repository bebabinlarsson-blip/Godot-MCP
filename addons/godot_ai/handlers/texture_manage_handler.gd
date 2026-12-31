@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Image/Texture resources, AtlasTexture, and inspection.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_image(params: Dictionary) -> Dictionary:
	var width: int = int(params.get("width", 64))
	var height: int = int(params.get("height", 64))
	var use_mipmaps: bool = params.get("use_mipmaps", false)
	var format_str: String = params.get("format", "rgba8").to_lower()
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	var img_format := Image.FORMAT_RGBA8
	if format_str == "rgb8":
		img_format = Image.FORMAT_RGB8
	elif format_str == "r8":
		img_format = Image.FORMAT_R8

	var img := Image.create(width, height, use_mipmaps, img_format)
	if params.has("fill_color"):
		var col_str: String = str(params["fill_color"])
		img.fill(Color.from_string(col_str, Color.WHITE))

	if not save_path.is_empty():
		var err := img.save_png(save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save image to: %s" % save_path)

	return {
		"success": true,
		"width": width,
		"height": height,
		"format": format_str,
		"save_path": save_path
	}


func create_atlas(params: Dictionary) -> Dictionary:
	var atlas_path: String = params.get("atlas_path", "")
	atlas_path = McpPathValidator.as_res(atlas_path)
	var atlas_path_err = McpPathValidator.read_error(atlas_path, "atlas_path")
	if atlas_path_err != null:
		return atlas_path_err
	var region_array: Array = params.get("region_rect", [0, 0, 32, 32])
	var filter_clip: bool = params.get("filter_clip", false)
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	if atlas_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "atlas_path is required")

	if not ResourceLoader.exists(atlas_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Atlas resource does not exist: %s" % atlas_path)

	var base_tex = load(atlas_path)
	if not base_tex is Texture2D:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target resource is not a Texture2D: %s" % atlas_path)

	var atlas_tex := AtlasTexture.new()
	atlas_tex.atlas = base_tex
	if region_array.size() >= 4:
		atlas_tex.region = Rect2(region_array[0], region_array[1], region_array[2], region_array[3])
	atlas_tex.filter_clip = filter_clip

	if not save_path.is_empty():
		var err := ResourceSaver.save(atlas_tex, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save AtlasTexture to: %s" % save_path)

	return {
		"success": true,
		"atlas_path": atlas_path,
		"save_path": save_path,
		"region": [atlas_tex.region.position.x, atlas_tex.region.position.y, atlas_tex.region.size.x, atlas_tex.region.size.y]
	}


func get_texture_info(params: Dictionary) -> Dictionary:
	var path: String = params.get("path", "")
	path = McpPathValidator.as_res(path)
	var path_err = McpPathValidator.read_error(path, "path")
	if path_err != null:
		return path_err
	if path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "path is required")

	if not ResourceLoader.exists(path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Texture file not found: %s" % path)

	var res = load(path)
	if not res is Texture2D:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource is not a Texture2D: %s" % path)

	var tex: Texture2D = res
	return {
		"success": true,
		"path": path,
		"width": tex.get_width(),
		"height": tex.get_height(),
		"class": tex.get_class()
	}


func create_curve_texture(params: Dictionary) -> Dictionary:
	var points: Array = params.get("points", [[0.0, 0.0], [1.0, 1.0]])
	var width: int = int(params.get("width", 256))
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	var curve := Curve.new()
	for pt in points:
		if pt is Array and pt.size() >= 2:
			curve.add_point(Vector2(float(pt[0]), float(pt[1])))

	var tex := CurveTexture.new()
	tex.curve = curve
	tex.width = width

	if not save_path.is_empty():
		var err := ResourceSaver.save(tex, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save CurveTexture to: %s" % save_path)

	return {
		"success": true,
		"width": width,
		"points_count": points.size(),
		"save_path": save_path
	}
