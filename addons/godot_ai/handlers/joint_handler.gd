@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")
const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles 2D and 3D physics joints scaffolding, configuration, and inspection.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func scaffold_joint_2d(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var joint_type: String = params.get("joint_type", "pin").to_lower()
	var joint: Joint2D
	if joint_type == "groove":
		joint = GrooveJoint2D.new()
	elif joint_type == "damped_spring" or joint_type == "spring":
		joint = DampedSpringJoint2D.new()
	else:
		joint = PinJoint2D.new()

	joint.name = params.get("node_name", "Joint2D")
	var node_a: String = params.get("node_a_path", "")
	var node_b: String = params.get("node_b_path", "")
	if not node_a.is_empty():
		var path_a: Variant = _child_node_path(scene_root, parent, node_a, "node_a_path")
		if path_a is Dictionary:
			joint.free()
			return path_a
		joint.node_a = path_a
	if not node_b.is_empty():
		var path_b: Variant = _child_node_path(scene_root, parent, node_b, "node_b_path")
		if path_b is Dictionary:
			joint.free()
			return path_b
		joint.node_b = path_b

	_add_to_scene(parent, joint, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(joint),
		"joint_class": joint.get_class()
	}


func scaffold_joint_3d(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var joint_type: String = params.get("joint_type", "pin").to_lower()
	var joint: Joint3D
	if joint_type == "hinge":
		joint = HingeJoint3D.new()
	elif joint_type == "slider":
		joint = SliderJoint3D.new()
	elif joint_type == "cone_twist":
		joint = ConeTwistJoint3D.new()
	elif joint_type == "generic_6dof" or joint_type == "6dof":
		joint = Generic6DOFJoint3D.new()
	else:
		joint = PinJoint3D.new()

	joint.name = params.get("node_name", "Joint3D")
	var node_a: String = params.get("node_a_path", "")
	var node_b: String = params.get("node_b_path", "")
	if not node_a.is_empty():
		var path_a: Variant = _child_node_path(scene_root, parent, node_a, "node_a_path")
		if path_a is Dictionary:
			joint.free()
			return path_a
		joint.node_a = path_a
	if not node_b.is_empty():
		var path_b: Variant = _child_node_path(scene_root, parent, node_b, "node_b_path")
		if path_b is Dictionary:
			joint.free()
			return path_b
		joint.node_b = path_b

	_add_to_scene(parent, joint, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(joint),
		"joint_class": joint.get_class()
	}


func configure_joint(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var joint_path: String = params.get("joint_path", "")
	var joint: Node = _find_scene_node(scene_root, joint_path)
	if joint == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Joint node not found: %s" % joint_path)

	var properties: Dictionary = params.get("properties", {})
	## Unknown names and values of the wrong type are refused, not counted.
	var coerced := NodeHandler.coerce_properties(joint, properties)
	if coerced.has("error"):
		return coerced
	var changes: Dictionary = coerced.values

	var reply := {
		"success": true,
		"joint_path": joint_path,
		"configured_count": properties.size(),
		"undoable": not changes.is_empty()
	}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
	else:
		_set_undoable(joint, changes, "Configure joint %s" % joint.name)
	return reply


func get_joint_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var joint_path: String = params.get("joint_path", "")
	var joint: Node = _find_scene_node(scene_root, joint_path)
	if joint == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Joint node not found: %s" % joint_path)

	return {
		"success": true,
		"joint_path": joint_path,
		"class": joint.get_class(),
		"node_a": str(joint.get("node_a")),
		"node_b": str(joint.get("node_b"))
	}
