@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Parallax2D, CanvasLayer, and VisibleOnScreenNotifier scaffolding.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func scaffold_parallax(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var node: Node = null
	if ClassDB.class_exists("Parallax2D"):
		node = ClassDB.instantiate("Parallax2D")
		var scroll_scale: Array = params.get("scroll_scale", [1.0, 1.0])
		if scroll_scale.size() >= 2:
			node.set("scroll_scale", Vector2(float(scroll_scale[0]), float(scroll_scale[1])))
		var repeat_size: Array = params.get("repeat_size", [0.0, 0.0])
		if repeat_size.size() >= 2:
			node.set("repeat_size", Vector2(float(repeat_size[0]), float(repeat_size[1])))
	else:
		node = ParallaxBackground.new()

	node.name = params.get("node_name", "Parallax2D")
	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"node_class": node.get_class()
	}


func scaffold_canvas_layer(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var layer := CanvasLayer.new()
	layer.name = params.get("node_name", "CanvasLayer")
	layer.layer = int(params.get("layer", 1))
	layer.follow_viewport_enabled = bool(params.get("follow_viewport", false))

	_add_to_scene(parent, layer, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(layer),
		"layer": layer.layer
	}


func scaffold_visibility_notifier(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var is_2d: bool = params.get("is_2d", true)
	var node: Node
	if is_2d:
		var n2 := VisibleOnScreenNotifier2D.new()
		var sz_arr: Array = params.get("rect_size", [100.0, 100.0])
		if sz_arr.size() >= 2:
			n2.rect = Rect2(-float(sz_arr[0]) * 0.5, -float(sz_arr[1]) * 0.5, float(sz_arr[0]), float(sz_arr[1]))
		node = n2
	else:
		var n3 := VisibleOnScreenNotifier3D.new()
		node = n3

	node.name = params.get("node_name", "VisibilityNotifier")
	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"is_2d": is_2d
	}


func get_parallax_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)

	return {
		"success": true,
		"node_path": node_path,
		"class": node.get_class()
	}
