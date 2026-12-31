@tool
extends RefCounted

## Built-in handlers execute synchronously, or register every detached
## coroutine with ScriptWork. Client/vision OS workers belong to the root's
## worker owners and are joined separately before any scripts are replaced.
## New async entry points MUST retain their ledger entry until they return,
## including early returns; a request timeout/disconnect must not clear it.
const ScriptWork := preload("res://addons/godot_ai/utils/script_work.gd")
const ErrorCodesBase := preload("res://addons/godot_ai/utils/error_codes.gd")


func quiesce_for_script_swap() -> Dictionary:
	return ScriptWork.quiescence()


## The scene being edited, or null when none is open.
func _get_scene_root() -> Node:
	return EditorInterface.get_edited_scene_root()


## Every path form the tools accept ("/Main/Child", "Child", "" for the root).
func _find_scene_node(scene_root: Node, node_path: String) -> Node:
	return scene_root if node_path.is_empty() else McpScenePath.resolve(node_path, scene_root)


## NodePath from a node that will be added under `parent` to the node `path`
## names (a scene path, or a path relative to the new node). Error dict if none.
func _child_node_path(scene_root: Node, parent: Node, path: String, param: String) -> Variant:
	var target: Node = null
	if path.begins_with("../"):
		target = parent.get_node_or_null(path.trim_prefix("../"))
	if target == null:
		target = _find_scene_node(scene_root, path)
	if target == null:
		return ErrorCodesBase.make(ErrorCodesBase.NODE_NOT_FOUND, "%s: node not found: %s" % [param, path])
	return NodePath("..") if target == parent else NodePath("../%s" % parent.get_path_to(target))


## The "/Main/Child" form that callers can pass straight back to any tool.
func _scene_path(node: Node) -> String:
	var clean := McpScenePath.from_node(node, _get_scene_root())
	return clean if not clean.is_empty() else str(node.get_path())


## Add `node` with any children it already has, as one undo step.
func _add_to_scene(parent: Node, node: Node, scene_root: Node) -> void:
	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: Add %s" % node.name)
	undo.add_do_method(parent, "add_child", node, true)
	undo.add_do_property(node, "owner", scene_root)
	for child in node.find_children("*", "", true, false):
		undo.add_do_property(child, "owner", scene_root)
	undo.add_do_reference(node)
	undo.add_undo_method(parent, "remove_child", node)
	undo.commit_action()


## Set several properties of one object as one undo step.
func _set_undoable(target: Object, properties: Dictionary, label: String) -> void:
	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: %s" % label)
	for property: String in properties:
		undo.add_do_property(target, property, properties[property])
		undo.add_undo_property(target, property, target.get(property))
	undo.commit_action()


## Run a second Godot on this project without freezing the editor, and answer
## the request when it exits. `result` is merged into the reply.
func _run_godot_deferred(
	connection: McpConnection, params: Dictionary, args: PackedStringArray, timeout_sec: float, result: Dictionary,
) -> Dictionary:
	var full_args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://")])
	full_args.append_array(args)
	# The child must not start a second copy of this plugin's server.
	var allow_headless := OS.get_environment("GODOT_AI_ALLOW_HEADLESS")
	OS.unset_environment("GODOT_AI_ALLOW_HEADLESS")
	var process := OS.execute_with_pipe(OS.get_executable_path(), full_args, false)
	if not allow_headless.is_empty():
		OS.set_environment("GODOT_AI_ALLOW_HEADLESS", allow_headless)
	if process.is_empty():
		return ErrorCodesBase.make(ErrorCodesBase.INTERNAL_ERROR, "Could not start %s" % OS.get_executable_path())
	_finish_godot_run(connection, str(params.get("_request_id", "")), process, timeout_sec, result)
	return {"_deferred": true, "_deferred_timeout_ms": int(timeout_sec * 1000.0) + 5000}


## `static`: the coroutine must outlive the handler, which a plugin reload frees.
static func _finish_godot_run(
	connection: McpConnection, request_id: String, process: Dictionary, timeout_sec: float, result: Dictionary,
) -> void:
	var work := ScriptWork.begin("run_godot")
	var tree := Engine.get_main_loop() as SceneTree
	var pid: int = process["pid"]
	var stdio: FileAccess = process["stdio"]
	var stderr: FileAccess = process["stderr"]
	var output := PackedByteArray()
	var started := Time.get_ticks_msec()
	var timed_out := false
	while true:
		await tree.process_frame
		var running := OS.is_process_running(pid)
		output.append_array(stdio.get_buffer(65536))
		output.append_array(stderr.get_buffer(65536))
		if not running:
			break
		if Time.get_ticks_msec() - started > int(timeout_sec * 1000.0):
			timed_out = true
			OS.kill(pid)
			break
	var chunk := stdio.get_buffer(65536)
	while not chunk.is_empty():
		output.append_array(chunk)
		chunk = stdio.get_buffer(65536)
	ScriptWork.finish(work)
	if not is_instance_valid(connection):
		return
	var text := output.get_string_from_utf8()
	if timed_out:
		connection.send_deferred_response(request_id, ErrorCodesBase.make(
			ErrorCodesBase.DEFERRED_TIMEOUT,
			"Godot did not finish within %d s and was stopped. Output so far:\n%s" % [int(timeout_sec), text.right(2000)]
		))
		return
	## Drop colour codes and progress lines: they hide the actual message.
	var noise := RegEx.create_from_string("\\x1b\\[[0-9;]*m|(?m)^\\[ *\\d+% \\].*\\n")
	text = noise.sub(text, "", true)
	var data := result.duplicate()
	var fail_on_exit: bool = data.get("_fail_on_exit", false)
	data.erase("_fail_on_exit")
	if fail_on_exit and OS.get_process_exit_code(pid) != 0:
		connection.send_deferred_response(request_id, ErrorCodesBase.make(
			ErrorCodesBase.INTERNAL_ERROR,
			"Godot exited with code %d. Output:\n%s" % [OS.get_process_exit_code(pid), text.right(2000)]
		))
		return
	data["exit_code"] = OS.get_process_exit_code(pid)
	data["success"] = data["exit_code"] == 0
	data["duration_ms"] = Time.get_ticks_msec() - started
	data["output"] = text.right(20000)
	connection.send_deferred_response(request_id, {"data": data})
