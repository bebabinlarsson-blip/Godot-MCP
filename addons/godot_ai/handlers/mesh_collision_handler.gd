@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

## Collision shapes from meshes: a static body under a MeshInstance3D, or the
## items of a new MeshLibrary.

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")
const _KINDS := ["trimesh", "convex", "multiple_convex"]


func collision_from_mesh(params: Dictionary) -> Dictionary:
	var kind := str(params.get("shape", "trimesh"))
	if not _KINDS.has(kind):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "Invalid shape '%s'. Valid: %s" % [kind, ", ".join(_KINDS)])
	var root := _get_scene_root()
	if root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open")
	var node_path := str(params.get("path", ""))
	var node := _find_scene_node(root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, McpScenePath.format_node_error(node_path, root))
	if not node is MeshInstance3D or (node as MeshInstance3D).mesh == null:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "'%s' must be a MeshInstance3D with a mesh" % node_path)
	if node != root and node.owner != root:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "'%s' belongs to an instanced scene; edit that scene instead" % node_path)
	var body_name := "%s_col" % node.name
	if node.has_node(NodePath(body_name)):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "'%s' already has a child named %s" % [node_path, body_name])
	var shapes := _shapes_for((node as MeshInstance3D).mesh, kind)
	if shapes.is_empty():
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not build a %s shape from this mesh" % kind)
	var body := StaticBody3D.new()
	body.name = body_name
	for shape: Shape3D in shapes:
		var collider := CollisionShape3D.new()
		collider.name = "CollisionShape3D"
		collider.shape = shape
		body.add_child(collider, true)
	_add_to_scene(node, body, root)
	return {"data": {"path": node_path, "body_path": _scene_path(body), "shape": kind,
		"shapes_count": shapes.size(), "undoable": true}}


func create_library(params: Dictionary) -> Dictionary:
	var save_path := McpPathValidator.as_res(str(params.get("save_path", "")))
	var save_err = McpPathValidator.write_error(save_path, "save_path")
	if save_err != null:
		return save_err
	if not save_path.get_extension() in ["tres", "res", "meshlib"]:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "save_path must end in .tres, .res or .meshlib")
	if FileAccess.file_exists(save_path) and not bool(params.get("overwrite", false)):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "%s already exists; pass overwrite=true to replace it" % save_path)
	var collision := str(params.get("collision", "trimesh"))
	if collision != "none" and not _KINDS.has(collision):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE,
			"Invalid collision '%s'. Valid: none, %s" % [collision, ", ".join(_KINDS)])
	var source_scene := str(params.get("source_scene", ""))
	var meshes: Variant = params.get("meshes", [])
	if not meshes is Array or source_scene.is_empty() == meshes.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Pass exactly one of source_scene or meshes (a list)")

	var gridmap: Node = null
	var gridmap_path := str(params.get("gridmap_path", ""))
	if not gridmap_path.is_empty():
		var root := _get_scene_root()
		gridmap = null if root == null else _find_scene_node(root, gridmap_path)
		if not gridmap is GridMap:
			return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "gridmap_path '%s' is not a GridMap in the open scene" % gridmap_path)

	var library := MeshLibrary.new()
	if not source_scene.is_empty():
		var scene_err = McpPathValidator.loadable_error(source_scene, "source_scene")
		if scene_err != null:
			return scene_err
		var packed: Resource = load(source_scene) if ResourceLoader.exists(source_scene) else null
		if not packed is PackedScene:
			return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "source_scene is not a scene: %s" % source_scene)
		var scene: Node = (packed as PackedScene).instantiate()
		var instances: Array = scene.find_children("*", "MeshInstance3D", true, false)
		if scene is MeshInstance3D:
			instances.push_front(scene)
		for instance: MeshInstance3D in instances:
			if instance.mesh == null:
				continue
			var mesh: Mesh = instance.mesh
			for surface in instance.get_surface_override_material_count():
				var material := instance.get_surface_override_material(surface)
				if material != null:
					if mesh == instance.mesh:
						mesh = mesh.duplicate()
					mesh.surface_set_material(surface, material)
			var basis_only := Transform3D(instance.transform.basis, Vector3.ZERO)
			var shapes: Array = []
			for collider: CollisionShape3D in instance.find_children("*", "CollisionShape3D", true, false):
				if collider.shape == null:
					continue
				var relative := collider.transform
				var above := collider.get_parent()
				while above != instance:
					if above is Node3D:
						relative = (above as Node3D).transform * relative
					above = above.get_parent()
				shapes.append_array([collider.shape, basis_only * relative])
			if shapes.is_empty() and collision != "none":
				for shape in _shapes_for(mesh, collision):
					shapes.append_array([shape, basis_only])
			_add_item(library, str(instance.name), mesh, basis_only, shapes)
		scene.free()
	else:
		for entry: Variant in meshes:
			var spec: Dictionary = entry if entry is Dictionary else {"mesh": entry}
			var mesh_path := str(spec.get("mesh", ""))
			var mesh_err = McpPathValidator.loadable_error(mesh_path, "meshes")
			if mesh_err != null:
				return mesh_err
			var mesh: Resource = load(mesh_path) if ResourceLoader.exists(mesh_path) else null
			if not mesh is Mesh:
				return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Not a Mesh resource: %s" % mesh_path)
			var kind := str(spec.get("collision", collision))
			if kind != "none" and not _KINDS.has(kind):
				return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "Invalid collision '%s' for %s" % [kind, mesh_path])
			var shapes: Array = []
			if kind != "none":
				for shape in _shapes_for(mesh, kind):
					shapes.append_array([shape, Transform3D.IDENTITY])
			_add_item(library, str(spec.get("name", mesh_path.get_file().get_basename())), mesh, Transform3D.IDENTITY, shapes)
	if library.get_item_list().is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "No meshes found, so no MeshLibrary was written")

	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	var err := ResourceSaver.save(library, save_path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not save %s: %s" % [save_path, error_string(err)])
	EditorInterface.get_resource_filesystem().update_file(save_path)
	var items: Array = []
	for id in library.get_item_list():
		items.append({"item": id, "name": library.get_item_name(id), "shapes_count": library.get_item_shapes(id).size() / 2})
	if gridmap != null:
		_set_undoable(gridmap, {"mesh_library": library}, "Assign MeshLibrary")
	return {"data": {"save_path": save_path, "items": items, "assigned_to": gridmap_path,
		"undoable": false, "assignment_undoable": gridmap != null}}


static func _add_item(library: MeshLibrary, item_name: String, mesh: Mesh, mesh_transform: Transform3D, shapes: Array) -> void:
	var id := library.get_last_unused_item_id()
	library.create_item(id)
	library.set_item_name(id, item_name)
	library.set_item_mesh(id, mesh)
	library.set_item_mesh_transform(id, mesh_transform)
	library.set_item_shapes(id, shapes)


static func _shapes_for(mesh: Mesh, kind: String) -> Array:
	var shapes: Array = []
	if kind == "trimesh":
		shapes.append(mesh.create_trimesh_shape())
	elif kind == "convex":
		shapes.append(mesh.create_convex_shape())
	else:
		var holder := MeshInstance3D.new()
		holder.mesh = mesh
		holder.create_multiple_convex_collisions()
		for collider: CollisionShape3D in holder.find_children("*", "CollisionShape3D", true, false):
			shapes.append(collider.shape)
		holder.free()
	return shapes.filter(func(shape): return shape != null)
