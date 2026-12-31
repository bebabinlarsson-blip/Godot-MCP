@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")
const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles 2D and 3D physics body configuration, impulses, collision masks, and scaffolding.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func configure_body(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)

	var properties: Dictionary = params.get("properties", {})
	## Unknown names and values of the wrong type are refused, not counted.
	var coerced := NodeHandler.coerce_properties(node, properties)
	if coerced.has("error"):
		return coerced
	var changes: Dictionary = coerced.values

	var reply := {
		"success": true,
		"node_path": node_path,
		"configured_count": properties.size(),
		"undoable": not changes.is_empty()
	}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
	else:
		_set_undoable(node, changes, "Configure body %s" % node.name)
	return reply


func apply_impulse(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)

	if node is RigidBody2D or node is RigidBody3D:
		for key in ["impulse", "position"]:
			var shape_err = McpJsonValues.vector_param_error(params, key, 3 if node is RigidBody3D else 2)
			if shape_err != null:
				return shape_err
	var impulse: Variant = params.get("impulse")
	var position: Variant = params.get("position")

	if node is RigidBody2D:
		var imp2: Vector2 = Vector2.ZERO
		if impulse is Array and impulse.size() >= 2:
			imp2 = Vector2(impulse[0], impulse[1])
		elif impulse is Vector2:
			imp2 = impulse
		if position != null:
			var pos2: Vector2 = Vector2.ZERO
			if position is Array and position.size() >= 2:
				pos2 = Vector2(position[0], position[1])
			elif position is Vector2:
				pos2 = position
			node.apply_impulse(imp2, pos2)
		else:
			node.apply_central_impulse(imp2)
	elif node is RigidBody3D:
		var imp3: Vector3 = Vector3.ZERO
		if impulse is Array and impulse.size() >= 3:
			imp3 = Vector3(impulse[0], impulse[1], impulse[2])
		elif impulse is Vector3:
			imp3 = impulse
		if position != null:
			var pos3: Vector3 = Vector3.ZERO
			if position is Array and position.size() >= 3:
				pos3 = Vector3(position[0], position[1], position[2])
			elif position is Vector3:
				pos3 = position
			node.apply_impulse(imp3, pos3)
		else:
			node.apply_central_impulse(imp3)
	else:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Target node is not a RigidBody2D or RigidBody3D: %s" % node.get_class())

	return {
		"success": true,
		"node_path": node_path,
		"class": node.get_class(),
		"undoable": false,
		"reason": "An impulse is runtime physics state and is not saved with the scene"
	}


func set_collision_layer_mask(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)

	if not (node is CollisionObject2D or node is CollisionObject3D):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Target node is not a CollisionObject2D or CollisionObject3D")

	var changes: Dictionary = {}
	if params.has("collision_layer"):
		changes["collision_layer"] = int(params["collision_layer"])
	if params.has("collision_mask"):
		changes["collision_mask"] = int(params["collision_mask"])
	if params.has("collision_priority"):
		changes["collision_priority"] = float(params["collision_priority"])
	if not changes.is_empty():
		_set_undoable(node, changes, "Set collision layers on %s" % node.name)

	var reply := {
		"success": true,
		"node_path": node_path,
		"collision_layer": node.get("collision_layer"),
		"collision_mask": node.get("collision_mask"),
		"undoable": not changes.is_empty()
	}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
	return reply


func scaffold_character_body(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var is_3d: bool = params.get("is_3d", false)
	var body_name: String = params.get("node_name", "Player")

	var body: Node
	var col_shape: Node

	if is_3d:
		body = CharacterBody3D.new()
		col_shape = CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		col_shape.set("shape", capsule)
	else:
		body = CharacterBody2D.new()
		col_shape = CollisionShape2D.new()
		var capsule := CapsuleShape2D.new()
		col_shape.set("shape", capsule)

	body.name = body_name
	col_shape.name = "CollisionShape"

	body.add_child(col_shape)
	_add_to_scene(parent, body, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(body),
		"collision_shape_path": _scene_path(col_shape),
		"is_3d": is_3d
	}


func get_body_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var node: Node = _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)

	var info: Dictionary = {
		"success": true,
		"node_path": node_path,
		"class": node.get_class(),
	}

	if node is CollisionObject2D or node is CollisionObject3D:
		info["collision_layer"] = node.get("collision_layer")
		info["collision_mask"] = node.get("collision_mask")
		info["collision_priority"] = node.get("collision_priority")

	if node is RigidBody2D or node is RigidBody3D:
		info["mass"] = node.get("mass")
		info["gravity_scale"] = node.get("gravity_scale")
		info["linear_damp"] = node.get("linear_damp")
		info["angular_damp"] = node.get("angular_damp")
		info["freeze"] = node.get("freeze")

	return info
