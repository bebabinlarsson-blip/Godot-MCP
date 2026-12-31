@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

## Saves a branch of the edited scene as its own .tscn and puts an instance of
## that scene where the branch was.

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")


func save_branch_as_scene(params: Dictionary) -> Dictionary:
	var root := _get_scene_root()
	if root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open")
	var node_path := str(params.get("path", ""))
	var node := _find_scene_node(root, node_path)
	if node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, McpScenePath.format_node_error(node_path, root))
	if node == root:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "The scene root cannot be saved as a branch; use scene_manage save_as")
	if node.owner != root:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "'%s' belongs to an instanced scene; edit that scene instead" % node_path)
	if not node.scene_file_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "'%s' is already an instance of %s" % [node_path, node.scene_file_path])
	var save_path := McpPathValidator.as_res(str(params.get("save_path", "")))
	var save_err = McpPathValidator.write_error(save_path, "save_path")
	if save_err != null:
		return save_err
	if save_path.get_extension() != "tscn" or save_path == root.scene_file_path:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "save_path must be a .tscn other than the open scene")
	if FileAccess.file_exists(save_path) and not bool(params.get("overwrite", false)):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "%s already exists; pass overwrite=true to replace it" % save_path)
	var external := _external_connections(node)
	if not external.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
			"Signal connections cross the branch boundary and would be lost; disconnect them first: %s" % ", ".join(external))

	var owned: Array[Node] = [node]
	for child in node.find_children("*", "", true, false):
		if child.owner == root:
			owned.append(child)
	var copy := node.duplicate()
	for child in owned.slice(1):
		copy.get_node(node.get_path_to(child)).owner = copy
	if copy is Node3D or copy is Node2D:
		copy.position *= 0
	var packed := PackedScene.new()
	var err := packed.pack(copy)
	copy.free()
	if err == OK:
		DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
		err = ResourceSaver.save(packed, save_path)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not save %s: %s" % [save_path, error_string(err)])
	EditorInterface.get_resource_filesystem().update_file(save_path)

	var saved: PackedScene = ResourceLoader.load(save_path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	var instance := saved.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	instance.name = node.name
	if node is Node3D or node is Node2D:
		instance.set("transform", node.get("transform"))
	var parent := node.get_parent()
	var index := node.get_index()
	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: Save %s as scene" % node.name)
	undo.add_do_method(parent, "remove_child", node)
	undo.add_do_method(parent, "add_child", instance, true)
	undo.add_do_method(parent, "move_child", instance, index)
	undo.add_do_method(instance, "set_owner", root)
	undo.add_do_reference(instance)
	undo.add_undo_method(parent, "remove_child", instance)
	undo.add_undo_method(parent, "add_child", node, true)
	undo.add_undo_method(parent, "move_child", node, index)
	for item in owned:
		undo.add_undo_method(item, "set_owner", root)
	undo.add_undo_reference(node)
	undo.commit_action()
	return {"data": {"path": _scene_path(instance), "save_path": save_path, "nodes_saved": owned.size(),
		"undoable": true, "file_kept_on_undo": true}}


static func _external_connections(branch: Node) -> PackedStringArray:
	var found := PackedStringArray()
	var nodes: Array = [branch]
	nodes.append_array(branch.find_children("*", "", true, false))
	var inside := func(object: Object) -> bool:
		return object == branch or (object is Node and branch.is_ancestor_of(object))
	for node: Node in nodes:
		for info in node.get_signal_list():
			for connection in node.get_signal_connection_list(info.name):
				var target: Object = connection.callable.get_object()
				if connection.flags & Object.CONNECT_PERSIST and target is Node and not inside.call(target):
					found.append("%s.%s -> %s" % [node.name, info.name, target.name])
		for connection in node.get_incoming_connections():
			var source: Object = connection.signal.get_object()
			if connection.flags & Object.CONNECT_PERSIST and source is Node and not inside.call(source):
				found.append("%s.%s -> %s" % [source.name, connection.signal.get_name(), node.name])
	return found
