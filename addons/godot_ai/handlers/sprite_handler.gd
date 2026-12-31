@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles 2D/3D sprites, SpriteFrames, MultiMeshInstance, and Line2D.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_sprite_frames(params: Dictionary) -> Dictionary:
	var sf := SpriteFrames.new()
	var animations: Array = params.get("animations", [])
	var save_path: String = params.get("save_path", "")
	save_path = McpPathValidator.as_res(save_path)
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err

	for anim in animations:
		if anim is Dictionary:
			var anim_name: String = anim.get("name", "default")
			if not sf.has_animation(StringName(anim_name)):
				sf.add_animation(StringName(anim_name))
			sf.set_animation_speed(StringName(anim_name), float(anim.get("fps", 5.0)))
			sf.set_animation_loop(StringName(anim_name), bool(anim.get("loop", true)))

	if not save_path.is_empty():
		var err := ResourceSaver.save(sf, save_path)
		if err != OK:
			return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save SpriteFrames to: %s" % save_path)

	var reply := {
		"success": true,
		"animation_count": sf.get_animation_names().size(),
		"save_path": save_path
	}
	if not save_path.is_empty():
		reply["undoable"] = false
		reply["reason"] = "The SpriteFrames file was written to disk"
	return reply


func scaffold_animated_sprite(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var sprite_type: String = params.get("sprite_type", "2d").to_lower()
	var node: Node
	if sprite_type == "3d":
		var s3 := AnimatedSprite3D.new()
		node = s3
	else:
		var s2 := AnimatedSprite2D.new()
		node = s2

	node.name = params.get("node_name", "AnimatedSprite")
	var frames_path: String = McpPathValidator.as_res(params.get("sprite_frames_path", ""))
	var frames_path_err = McpPathValidator.resource_error(frames_path, "frames_path", "SpriteFrames")
	if frames_path_err != null:
		return frames_path_err
	if not frames_path.is_empty():
		if ResourceLoader.exists(frames_path):
			var res = load(frames_path)
			if res is SpriteFrames:
				node.set("sprite_frames", res)

	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"sprite_type": sprite_type
	}


func scaffold_multimesh(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var is_2d: bool = params.get("is_2d", false)
	var instance_count: int = int(params.get("instance_count", 100))
	var node: Node

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D if is_2d else MultiMesh.TRANSFORM_3D
	mm.instance_count = instance_count

	if is_2d:
		var mmi2 := MultiMeshInstance2D.new()
		mmi2.multimesh = mm
		node = mmi2
	else:
		var mmi3 := MultiMeshInstance3D.new()
		var mesh_type: String = params.get("mesh_type", "box").to_lower()
		var primitive: PrimitiveMesh = BoxMesh.new()
		if mesh_type == "sphere":
			primitive = SphereMesh.new()
		elif mesh_type == "cylinder":
			primitive = CylinderMesh.new()
		mm.mesh = primitive
		mmi3.multimesh = mm
		node = mmi3

	node.name = params.get("node_name", "MultiMeshInstance")
	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"instance_count": instance_count,
		"is_2d": is_2d
	}


func configure_line_2d(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if not node is Line2D:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target node is not a Line2D: %s" % node_path)

	var line: Line2D = node
	var pts_array: Array = params.get("points", [])
	var packed_pts := PackedVector2Array()
	for pt in pts_array:
		if pt is Array and pt.size() >= 2:
			packed_pts.append(Vector2(float(pt[0]), float(pt[1])))

	var changes: Dictionary = {}
	if not packed_pts.is_empty():
		changes["points"] = packed_pts
	if params.has("width"):
		changes["width"] = float(params["width"])
	if params.has("default_color"):
		changes["default_color"] = Color.from_string(str(params["default_color"]), Color.WHITE)
	if not changes.is_empty():
		_set_undoable(line, changes, "Configure %s" % line.name)

	var reply := {
		"success": true,
		"node_path": node_path,
		"points_count": line.points.size(),
		"width": line.width,
		"undoable": not changes.is_empty()
	}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
	return reply
