@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Global Illumination, Decals, ReflectionProbes, VoxelGI, and LightmapGI.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_decal(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var parent_path: String = params.get("parent_path", "")
	var parent_node := _find_scene_node(scene_root, parent_path)
	if parent_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found at: %s" % parent_path)

	var name_str: String = params.get("name", "Decal")
	var size_arr: Array = params.get("size", [2.0, 2.0, 2.0])
	var texture_albedo_path: String = params.get("texture_albedo", "")

	var albedo_err = McpPathValidator.read_error(texture_albedo_path, "texture_albedo")
	if albedo_err != null:
		return albedo_err

	var decal := Decal.new()
	decal.name = name_str
	if size_arr.size() >= 3:
		decal.size = Vector3(float(size_arr[0]), float(size_arr[1]), float(size_arr[2]))

	if not texture_albedo_path.is_empty() and ResourceLoader.exists(texture_albedo_path):
		var tex: Texture2D = load(texture_albedo_path)
		if tex != null:
			decal.texture_albedo = tex

	_add_to_scene(parent_node, decal, scene_root)

	return {
		"status": "ok",
		"undoable": true,
		"node_path": str(scene_root.get_path_to(decal)),
		"size": [decal.size.x, decal.size.y, decal.size.z],
	}


func configure_decal(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var node_path: String = params.get("node_path", "")
	var decal: Decal = _find_scene_node(scene_root, node_path) as Decal
	if decal == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Decal node not found at: %s" % node_path)

	var changes: Dictionary = {}
	var shape_err = McpJsonValues.vector_param_error(params, "size", 3)
	if shape_err != null:
		return shape_err
	if params.has("size"):
		changes["size"] = Vector3(float(params["size"][0]), float(params["size"][1]), float(params["size"][2]))

	for key in ["texture_albedo", "texture_normal", "texture_orm"]:
		var texture_path := str(params.get(key, ""))
		var texture_err = McpPathValidator.read_error(texture_path, key)
		if texture_err != null:
			return texture_err
		if not texture_path.is_empty():
			if not ResourceLoader.exists(texture_path):
				return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "%s not found: %s" % [key, texture_path])
			changes[key] = load(texture_path)

	for key in ["emission_energy", "upper_fade", "lower_fade"]:
		if params.has(key):
			changes[key] = float(params[key])

	if not changes.is_empty():
		_set_undoable(decal, changes, "Configure decal %s" % decal.name)

	return {
		"status": "ok",
		"undoable": not changes.is_empty(),
		"node_path": str(scene_root.get_path_to(decal)),
		"size": [decal.size.x, decal.size.y, decal.size.z],
	}


func create_reflection_probe(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var parent_path: String = params.get("parent_path", "")
	var parent_node := _find_scene_node(scene_root, parent_path)
	if parent_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found at: %s" % parent_path)

	var name_str: String = params.get("name", "ReflectionProbe")
	var size_arr: Array = params.get("size", [20.0, 20.0, 20.0])
	var update_mode_str: String = params.get("update_mode", "once")

	var probe := ReflectionProbe.new()
	probe.name = name_str
	if size_arr.size() >= 3:
		probe.size = Vector3(float(size_arr[0]), float(size_arr[1]), float(size_arr[2]))

	if update_mode_str == "always":
		probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	else:
		probe.update_mode = ReflectionProbe.UPDATE_ONCE

	_add_to_scene(parent_node, probe, scene_root)

	return {
		"status": "ok",
		"undoable": true,
		"node_path": str(scene_root.get_path_to(probe)),
		"size": [probe.size.x, probe.size.y, probe.size.z],
	}


func create_voxel_gi(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var parent_path: String = params.get("parent_path", "")
	var parent_node := _find_scene_node(scene_root, parent_path)
	if parent_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found at: %s" % parent_path)

	var name_str: String = params.get("name", "VoxelGI")
	var size_arr: Array = params.get("size", [20.0, 20.0, 20.0])
	var subdivide_val: int = int(params.get("subdivide", 1))

	var voxel_gi := VoxelGI.new()
	voxel_gi.name = name_str
	if size_arr.size() >= 3:
		voxel_gi.size = Vector3(float(size_arr[0]), float(size_arr[1]), float(size_arr[2]))
	voxel_gi.subdiv = subdivide_val

	_add_to_scene(parent_node, voxel_gi, scene_root)

	return {
		"status": "ok",
		"undoable": true,
		"node_path": str(scene_root.get_path_to(voxel_gi)),
		"size": [voxel_gi.size.x, voxel_gi.size.y, voxel_gi.size.z],
	}


func create_lightmap_gi(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var parent_path: String = params.get("parent_path", "")
	var parent_node := _find_scene_node(scene_root, parent_path)
	if parent_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found at: %s" % parent_path)

	var name_str: String = params.get("name", "LightmapGI")
	var bounces_val: int = int(params.get("bounces", 3))

	var lightmap := LightmapGI.new()
	lightmap.name = name_str
	lightmap.bounces = bounces_val

	_add_to_scene(parent_node, lightmap, scene_root)

	return {
		"status": "ok",
		"undoable": true,
		"node_path": str(scene_root.get_path_to(lightmap)),
		"bounces": lightmap.bounces,
	}


func get_gi_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene root available.")

	var node_path: String = params.get("node_path", "")
	var node := _find_scene_node(scene_root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found at: %s" % node_path)

	var info: Dictionary = {
		"class": node.get_class(),
		"name": node.name,
		"path": str(scene_root.get_path_to(node)),
	}

	if node is Decal:
		var d: Decal = node as Decal
		info["size"] = [d.size.x, d.size.y, d.size.z]
		info["emission_energy"] = d.emission_energy
		info["upper_fade"] = d.upper_fade
		info["lower_fade"] = d.lower_fade
	elif node is ReflectionProbe:
		var rp: ReflectionProbe = node as ReflectionProbe
		info["size"] = [rp.size.x, rp.size.y, rp.size.z]
		info["update_mode"] = rp.update_mode
	elif node is VoxelGI:
		var v: VoxelGI = node as VoxelGI
		info["size"] = [v.size.x, v.size.y, v.size.z]
		info["subdivide"] = v.subdiv
	elif node is LightmapGI:
		var lm: LightmapGI = node as LightmapGI
		info["bounces"] = lm.bounces
		info["quality"] = lm.quality

	return {"status": "ok", "info": info}
