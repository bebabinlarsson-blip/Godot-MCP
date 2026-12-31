@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles 2D/3D light nodes, shadows, decals, and reflection/GI probes.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func scaffold_light_3d(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var type_str: String = params.get("type", "DirectionalLight3D").to_lower()
	var node_name: String = params.get("name", "Light3D")
	var energy: float = float(params.get("energy", 1.0))
	var shadows: bool = bool(params.get("shadows", true))

	var light: Light3D = null
	match type_str:
		"omnilight3d", "omni":
			var omni := OmniLight3D.new()
			omni.omni_range = float(params.get("range", 5.0))
			omni.omni_attenuation = float(params.get("attenuation", 1.0))
			light = omni
		"spotlight3d", "spot":
			var spot := SpotLight3D.new()
			spot.spot_range = float(params.get("range", 5.0))
			spot.spot_angle = float(params.get("spot_angle", 45.0))
			light = spot
		_:
			light = DirectionalLight3D.new()

	light.name = node_name
	light.light_energy = energy
	light.shadow_enabled = shadows

	if params.has("color") and params["color"] is Array and params["color"].size() >= 3:
		var c: Array = params["color"]
		light.light_color = Color(float(c[0]), float(c[1]), float(c[2]))

	_add_to_scene(parent, light, scene_root)

	return {
		"success": true,
		"undoable": true,
		"light_path": _scene_path(light),
		"type": light.get_class()
	}


func scaffold_light_2d(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var type_str: String = params.get("type", "PointLight2D").to_lower()
	var node_name: String = params.get("name", "Light2D")
	var energy: float = float(params.get("energy", 1.0))
	var shadows: bool = bool(params.get("shadows", false))

	var light: Light2D = null
	if type_str == "directionallight2d" or type_str == "directional":
		light = DirectionalLight2D.new()
	else:
		light = PointLight2D.new()

	light.name = node_name
	light.energy = energy
	light.shadow_enabled = shadows

	if params.has("color") and params["color"] is Array and params["color"].size() >= 3:
		var c: Array = params["color"]
		light.color = Color(float(c[0]), float(c[1]), float(c[2]))

	_add_to_scene(parent, light, scene_root)

	return {
		"success": true,
		"undoable": true,
		"light_path": _scene_path(light),
		"type": light.get_class()
	}


func scaffold_decal(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var albedo_path := McpPathValidator.as_res(str(params.get("texture_albedo", "")))
	var albedo_err = McpPathValidator.read_error(albedo_path, "texture_albedo")
	if albedo_err != null:
		return albedo_err

	var decal := Decal.new()
	decal.name = params.get("name", "Decal")
	if params.has("size") and params["size"] is Array and params["size"].size() >= 3:
		var s: Array = params["size"]
		decal.size = Vector3(float(s[0]), float(s[1]), float(s[2]))

	if not albedo_path.is_empty():
		var tex := ResourceLoader.load(albedo_path)
		if tex is Texture2D:
			decal.texture_albedo = tex

	_add_to_scene(parent, decal, scene_root)

	return {
		"success": true,
		"undoable": true,
		"decal_path": _scene_path(decal)
	}


func scaffold_probe(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var type_str: String = params.get("type", "ReflectionProbe").to_lower()
	var node_name: String = params.get("name", "Probe")
	var probe_node: Node = null

	match type_str:
		"lightmapgi", "lightmap":
			probe_node = LightmapGI.new()
		"voxelgi", "voxel":
			probe_node = VoxelGI.new()
		_:
			var rp := ReflectionProbe.new()
			if params.has("size") and params["size"] is Array and params["size"].size() >= 3:
				var s: Array = params["size"]
				rp.size = Vector3(float(s[0]), float(s[1]), float(s[2]))
			probe_node = rp

	probe_node.name = node_name
	_add_to_scene(parent, probe_node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"probe_path": _scene_path(probe_node),
		"type": probe_node.get_class()
	}


func set_light_properties(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var light_path: String = params.get("light_path", "")
	var node := _find_scene_node(scene_root, light_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Light node not found: %s" % light_path)

	var changes: Dictionary = {}
	if node is Light3D or node is Light2D:
		var prefix := "light_" if node is Light3D else ""
		if params.has("energy"): changes[prefix + "energy"] = float(params["energy"])
		if params.has("shadows"): changes["shadow_enabled"] = bool(params["shadows"])
		if node is Light3D and params.has("volumetric_fog_energy"):
			changes["light_volumetric_fog_energy"] = float(params["volumetric_fog_energy"])
		if params.has("color") and params["color"] is Array and params["color"].size() >= 3:
			var c: Array = params["color"]
			changes[prefix + "color"] = Color(float(c[0]), float(c[1]), float(c[2]))

	var reply := {"success": true, "light_path": _scene_path(node), "undoable": not changes.is_empty()}
	if changes.is_empty():
		reply["reason"] = "Nothing to change"
	else:
		_set_undoable(node, changes, "Set light %s" % node.name)
	return reply


func get_light_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var light_path: String = params.get("light_path", "")
	var node := _find_scene_node(scene_root, light_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Light node not found: %s" % light_path)

	if node is Light3D:
		return {
			"success": true,
			"type": node.get_class(),
			"energy": node.light_energy,
			"shadow_enabled": node.shadow_enabled,
			"color": [node.light_color.r, node.light_color.g, node.light_color.b],
			"volumetric_fog_energy": node.light_volumetric_fog_energy
		}
	elif node is Light2D:
		return {
			"success": true,
			"type": node.get_class(),
			"energy": node.energy,
			"shadow_enabled": node.shadow_enabled,
			"color": [node.color.r, node.color.g, node.color.b]
		}

	return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Node is not a Light2D or Light3D")
