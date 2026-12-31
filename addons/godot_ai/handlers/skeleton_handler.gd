@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Skeleton3D bone inspection, bone pose modification, BoneAttachment3D sockets,
## and PhysicalBone3D ragdoll generation.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func _find_skeleton(scene_root: Node, path_hint: String = "") -> Skeleton3D:
	if not path_hint.is_empty():
		var target := _find_scene_node(scene_root, path_hint)
		return target as Skeleton3D

	var stack: Array[Node] = [scene_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Skeleton3D:
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null


func get_skeleton_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var skel_path: String = params.get("skeleton_path", "")
	var skel := _find_skeleton(scene_root, skel_path)
	if skel == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Skeleton3D not found at: %s" % skel_path)

	var count := skel.get_bone_count()
	var bones: Array = []
	for i in range(count):
		var b_name := skel.get_bone_name(i)
		var parent_idx := skel.get_bone_parent(i)
		var rest := skel.get_bone_rest(i)
		var pose_pos := skel.get_bone_pose_position(i)
		var pose_rot := skel.get_bone_pose_rotation(i)
		var pose_scale := skel.get_bone_pose_scale(i)
		bones.append({
			"index": i,
			"name": b_name,
			"parent_index": parent_idx,
			"rest_position": [rest.origin.x, rest.origin.y, rest.origin.z],
			"pose_position": [pose_pos.x, pose_pos.y, pose_pos.z],
			"pose_rotation": [pose_rot.x, pose_rot.y, pose_rot.z, pose_rot.w],
			"pose_scale": [pose_scale.x, pose_scale.y, pose_scale.z]
		})

	return {
		"success": true,
		"skeleton_path": _scene_path(skel),
		"bone_count": count,
		"bones": bones
	}


func set_bone_pose(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var skel_path: String = params.get("skeleton_path", "")
	var skel := _find_skeleton(scene_root, skel_path)
	if skel == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Skeleton3D not found at: %s" % skel_path)

	var bone_name: String = params.get("bone_name", "")
	var bone_idx := skel.find_bone(bone_name)
	if bone_idx < 0:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Bone not found: %s" % bone_name)

	## Property -> new value; the getters and setters are named after the property.
	var changes: Dictionary = {}
	for key in ["position", "scale"]:
		var shape_err = McpJsonValues.vector_param_error(params, key, 3)
		if shape_err != null:
			return shape_err
	var rotation: Variant = params.get("rotation")
	if rotation != null and (not rotation is Array or not rotation.size() in [3, 4]
			or not rotation.all(McpJsonValues._is_number)):
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE,
			"rotation must be [x, y, z] (euler radians) or a quaternion [x, y, z, w]")
	if params.has("position") and params["position"] is Array and params["position"].size() >= 3:
		var p: Array = params["position"]
		changes["position"] = Vector3(float(p[0]), float(p[1]), float(p[2]))

	if params.has("rotation") and params["rotation"] is Array:
		var r: Array = params["rotation"]
		if r.size() == 4:
			changes["rotation"] = Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		elif r.size() == 3:
			changes["rotation"] = Quaternion.from_euler(Vector3(float(r[0]), float(r[1]), float(r[2])))

	if params.has("scale") and params["scale"] is Array and params["scale"].size() >= 3:
		var s: Array = params["scale"]
		changes["scale"] = Vector3(float(s[0]), float(s[1]), float(s[2]))

	var reply := {
		"success": true,
		"bone_name": bone_name,
		"bone_index": bone_idx,
		"undoable": not changes.is_empty()
	}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
		return reply

	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: Pose bone %s" % bone_name)
	for part: String in changes:
		var setter := "set_bone_pose_" + part
		undo.add_do_method(skel, setter, bone_idx, changes[part])
		undo.add_undo_method(skel, setter, bone_idx, skel.call("get_bone_pose_" + part, bone_idx))
	undo.commit_action()
	return reply


func scaffold_bone_attachment(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var skel_path: String = params.get("skeleton_path", "")
	var skel := _find_skeleton(scene_root, skel_path)
	if skel == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Skeleton3D not found at: %s" % skel_path)

	var bone_name: String = params.get("bone_name", "")
	var bone_idx := skel.find_bone(bone_name)
	if bone_idx < 0:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Bone not found: %s" % bone_name)

	var node_name: String = params.get("name", "BoneAttachment3D")
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name
	attachment.bone_name = bone_name

	_add_to_scene(skel, attachment, scene_root)

	return {
		"success": true,
		"undoable": true,
		"attachment_path": _scene_path(attachment),
		"bone_name": bone_name
	}


func scaffold_ragdoll(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var skel_path: String = params.get("skeleton_path", "")
	var skel := _find_skeleton(scene_root, skel_path)
	if skel == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Skeleton3D not found at: %s" % skel_path)

	var bone_count := skel.get_bone_count()
	if bone_count == 0:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Skeleton3D has no bones")

	var col_layer: int = int(params.get("collision_layer", 1))
	var col_mask: int = int(params.get("collision_mask", 1))
	var mass_per_bone: float = float(params.get("total_mass", 70.0)) / float(max(1, bone_count))

	var created_count := 0
	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: Scaffold ragdoll on %s" % skel.name)
	for i in range(bone_count):
		var b_name := skel.get_bone_name(i)
		var pb := PhysicalBone3D.new()
		pb.name = "PhysicalBone_%s" % b_name
		pb.bone_name = b_name
		pb.collision_layer = col_layer
		pb.collision_mask = col_mask
		pb.mass = mass_per_bone

		var col_shape := CollisionShape3D.new()
		col_shape.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.1
		cap.height = 0.4
		col_shape.shape = cap

		pb.add_child(col_shape)
		undo.add_do_method(skel, "add_child", pb, true)
		undo.add_do_property(pb, "owner", scene_root)
		undo.add_do_property(col_shape, "owner", scene_root)
		undo.add_do_reference(pb)
		undo.add_undo_method(skel, "remove_child", pb)
		created_count += 1
	undo.commit_action()

	return {
		"success": true,
		"undoable": true,
		"skeleton_path": _scene_path(skel),
		"physical_bones_created": created_count
	}
