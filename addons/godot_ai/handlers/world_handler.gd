@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")
const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")

## Handles WorldEnvironment, Sky materials, Volumetric Fog, and CameraAttributes.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


## Apply environment and WorldEnvironment changes as one undo step, creating
## the node or its Environment when missing. Returns the WorldEnvironment.
func _apply_world(scene_root: Node, world_env_path: String, env_changes: Dictionary, node_changes: Dictionary = {}) -> Node:
	var world_node: Node = null
	if not world_env_path.is_empty():
		world_node = _find_scene_node(scene_root, world_env_path)
		if not world_node is WorldEnvironment:
			return null
	else:
		# Search for existing WorldEnvironment
		for child in scene_root.find_children("*", "WorldEnvironment", true, false):
			world_node = child
			break

	var is_new := world_node == null
	if is_new:
		world_node = WorldEnvironment.new()
		world_node.name = "WorldEnvironment"

	var env: Environment = world_node.get("environment")
	var changes := node_changes.duplicate()
	if env == null:
		env = Environment.new()
		for prop: String in env_changes:
			env.set(prop, env_changes[prop])
		changes["environment"] = env
	elif not env_changes.is_empty():
		## The scene root pins the action to the scene's history even when the
		## Environment is a .tres file.
		var undo := EditorInterface.get_editor_undo_redo()
		undo.create_action("MCP: Configure environment", UndoRedo.MERGE_DISABLE, scene_root)
		for prop: String in env_changes:
			undo.add_do_property(env, prop, env_changes[prop])
			undo.add_undo_property(env, prop, env.get(prop))
		for prop: String in changes:
			undo.add_do_property(world_node, prop, changes[prop])
			undo.add_undo_property(world_node, prop, world_node.get(prop))
		undo.commit_action()
		return world_node

	if is_new:
		for prop: String in changes:
			world_node.set(prop, changes[prop])
		_add_to_scene(scene_root, world_node, scene_root)
	elif not changes.is_empty():
		_set_undoable(world_node, changes, "Configure %s" % world_node.name)
	return world_node


func configure_world_environment(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var properties: Dictionary = params.get("properties", {})
	var coerced := NodeHandler.coerce_properties(Environment.new(), properties)
	if coerced.has("error"):
		return coerced
	var node := _apply_world(scene_root, params.get("node_path", ""), coerced.values)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "WorldEnvironment not found at: %s" % params.get("node_path", ""))

	return {
		"success": true,
		"node_path": _scene_path(node),
		"configured_count": properties.size(),
		"undoable": true
	}


func create_sky_material(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var sky_type: String = params.get("sky_type", "procedural").to_lower()
	var sky := Sky.new()

	if sky_type == "panorama":
		var pano_mat := PanoramaSkyMaterial.new()
		var texture_path: String = params.get("texture_path", "")
		var texture_path_err = McpPathValidator.resource_error(texture_path, "texture_path", "Texture2D")
		if texture_path_err != null:
			return texture_path_err
		if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
			pano_mat.panorama = load(texture_path)
		sky.sky_material = pano_mat
	else:
		var proc_mat := ProceduralSkyMaterial.new()
		var sky_top_color: String = params.get("sky_top_color", "")
		if not sky_top_color.is_empty():
			proc_mat.sky_top_color = Color.from_string(sky_top_color, proc_mat.sky_top_color)
		var ground_bottom_color: String = params.get("ground_bottom_color", "")
		if not ground_bottom_color.is_empty():
			proc_mat.ground_bottom_color = Color.from_string(
				ground_bottom_color, proc_mat.ground_bottom_color
			)
		sky.sky_material = proc_mat

	var node := _apply_world(
		scene_root, params.get("node_path", ""), {"background_mode": Environment.BG_SKY, "sky": sky}
	)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "WorldEnvironment not found at: %s" % params.get("node_path", ""))
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "WorldEnvironment not found at: %s" % params.get("node_path", ""))

	return {
		"success": true,
		"node_path": _scene_path(node),
		"sky_type": sky_type,
		"undoable": true
	}


func set_volumetric_fog(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var changes: Dictionary = {"volumetric_fog_enabled": bool(params.get("enabled", true))}
	for key in ["density", "anisotropy", "length"]:
		if params.has(key):
			changes["volumetric_fog_" + key] = float(params[key])
	if params.has("albedo"):
		changes["volumetric_fog_albedo"] = Color.from_string(str(params["albedo"]), Color.WHITE)
	if params.has("emission"):
		changes["volumetric_fog_emission"] = Color.from_string(str(params["emission"]), Color.BLACK)
	var node := _apply_world(scene_root, params.get("node_path", ""), changes)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "WorldEnvironment not found at: %s" % params.get("node_path", ""))
	var env: Environment = node.get("environment")

	return {
		"success": true,
		"node_path": _scene_path(node),
		"volumetric_fog_enabled": env != null and env.volumetric_fog_enabled,
		"density": env.volumetric_fog_density if env != null else 0.0,
		"undoable": true
	}


func configure_camera_attributes(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var node_path: String = params.get("node_path", "")
	var target_node: Node = _find_scene_node(scene_root, node_path)
	if target_node == null and not node_path.is_empty():
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % node_path)
	var attr_type: String = params.get("attribute_type", "practical").to_lower()
	var attrs: CameraAttributes
	if attr_type == "physical":
		attrs = CameraAttributesPhysical.new()
	else:
		attrs = CameraAttributesPractical.new()

	var properties: Dictionary = params.get("properties", {})
	var set_error: Variant = NodeHandler.set_properties(attrs, properties)
	if set_error != null:
		return set_error

	## Camera3D calls the slot `attributes`; WorldEnvironment `camera_attributes`.
	## An empty path means the scene's WorldEnvironment unless the root has a slot.
	var slot := "attributes" if target_node is Camera3D else "camera_attributes"
	if target_node == null or (node_path.is_empty() and not slot in target_node):
		target_node = _apply_world(scene_root, "", {}, {"camera_attributes": attrs})
	elif slot in target_node:
		_set_undoable(target_node, {slot: attrs}, "Set camera attributes on %s" % target_node.name)
	else:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "%s cannot take camera attributes" % target_node.get_class())

	return {
		"success": true,
		"node_path": _scene_path(target_node),
		"attribute_type": attr_type,
		"undoable": true
	}


func get_world_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var world_env_path: String = params.get("node_path", "")
	var world_node: Node = null
	if not world_env_path.is_empty():
		world_node = _find_scene_node(scene_root, world_env_path)
		if not world_node is WorldEnvironment:
			return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "WorldEnvironment not found at: %s" % world_env_path)
	else:
		for child in scene_root.find_children("*", "WorldEnvironment", true, false):
			world_node = child
			break

	if world_node == null:
		return {
			"success": true,
			"has_world_environment": false
		}

	var env: Environment = world_node.get("environment")
	var info: Dictionary = {
		"success": true,
		"has_world_environment": true,
		"node_path": _scene_path(world_node),
		"background_mode": env.background_mode if env != null else -1,
		"volumetric_fog_enabled": env.volumetric_fog_enabled if env != null else false,
		"glow_enabled": env.glow_enabled if env != null else false,
		"ssr_enabled": env.ssr_enabled if env != null else false,
		"ssao_enabled": env.ssao_enabled if env != null else false,
		"sdfgi_enabled": env.sdfgi_enabled if env != null else false,
	}
	return info
