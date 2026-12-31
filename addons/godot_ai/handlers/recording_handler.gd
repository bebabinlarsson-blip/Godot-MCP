@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Viewport frame capture and MovieWriter configuration.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func capture_viewport(params: Dictionary) -> Dictionary:
	var target_path: String = params.get("target_path", "res://screenshot.png")
	target_path = McpPathValidator.as_res(target_path)
	var target_path_err = McpPathValidator.write_error(target_path, "target_path")
	if target_path_err != null:
		return target_path_err

	var vp_path: String = params.get("viewport_path", "")
	var target_vp: Viewport = null

	var tree := Engine.get_main_loop() as SceneTree
	var scene_root := _get_scene_root()

	if not vp_path.is_empty() and scene_root != null:
		var node := _find_scene_node(scene_root, vp_path)
		if node is Viewport:
			target_vp = node

	if target_vp == null and tree != null and tree.root != null:
		target_vp = tree.root

	if target_vp == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Could not find a valid Viewport to capture")

	var tex: ViewportTexture = target_vp.get_texture()
	if tex == null:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Viewport has no valid texture")

	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to extract image from ViewportTexture")

	var err := img.save_png(target_path)
	return {
		"success": (err == OK),
		"target_path": target_path,
		"width": img.get_width(),
		"height": img.get_height()
	}


func configure_movie_writer(params: Dictionary) -> Dictionary:
	var movie_file: String = params.get("movie_file", "res://movie.avi")
	var movie_file_err = McpPathValidator.write_error(movie_file, "movie_file")
	if movie_file_err != null:
		return movie_file_err
	var fps: int = int(params.get("fps", 60))
	var quality: float = float(params.get("quality", 0.8))

	ProjectSettings.set_setting("editor/movie_writer/movie_file", movie_file)
	ProjectSettings.set_setting("editor/movie_writer/fps", fps)
	ProjectSettings.set_setting("editor/movie_writer/mjpeg_quality", quality)
	ProjectSettings.save()

	return {
		"success": true,
		"movie_file": movie_file,
		"fps": fps,
		"quality": quality
	}


func get_writer_status(_params: Dictionary) -> Dictionary:
	var is_movie: bool = OS.has_feature("movie")
	var movie_file: String = ""
	if ProjectSettings.has_setting("editor/movie_writer/movie_file"):
		movie_file = ProjectSettings.get_setting("editor/movie_writer/movie_file")

	return {
		"success": true,
		"movie_mode_active": is_movie,
		"configured_movie_file": movie_file
	}
