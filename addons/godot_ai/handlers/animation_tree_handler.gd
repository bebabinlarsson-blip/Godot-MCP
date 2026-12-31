@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles AnimationTree state machines, blend trees, and transitions.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func scaffold_state_machine(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var at := AnimationTree.new()
	at.name = params.get("node_name", "AnimationTree")
	var sm := AnimationNodeStateMachine.new()
	at.tree_root = sm

	var anim_player: String = params.get("anim_player_path", "")
	if not anim_player.is_empty():
		var player_ref: Variant = _child_node_path(scene_root, parent, anim_player, "anim_player_path")
		if player_ref is Dictionary:
			at.free()
			return player_ref
		at.anim_player = player_ref

	_add_to_scene(parent, at, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(at),
		"root_type": "AnimationNodeStateMachine"
	}


func add_state(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var tree_path: String = params.get("tree_path", "")
	var tree_node: Node = _find_scene_node(scene_root, tree_path)
	if not tree_node is AnimationTree:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target node is not an AnimationTree: %s" % tree_path)

	var at: AnimationTree = tree_node
	if not at.tree_root is AnimationNodeStateMachine:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "AnimationTree root is not an AnimationNodeStateMachine")

	var sm: AnimationNodeStateMachine = at.tree_root
	var state_name: String = params.get("state_name", "")
	if state_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "state_name is required")

	var anim_name: String = params.get("animation_name", "")
	var node_anim := AnimationNodeAnimation.new()
	if not anim_name.is_empty():
		node_anim.animation = StringName(anim_name)

	var pos_array: Array = params.get("position", [0, 0])
	var pos := Vector2(0, 0)
	if pos_array.size() >= 2:
		pos = Vector2(float(pos_array[0]), float(pos_array[1]))

	sm.add_node(StringName(state_name), node_anim, pos)

	return {
		"success": true,
		"tree_path": tree_path,
		"state_name": state_name,
		"animation": anim_name
	}


func add_transition(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var tree_path: String = params.get("tree_path", "")
	var tree_node: Node = _find_scene_node(scene_root, tree_path)
	if not tree_node is AnimationTree:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target node is not an AnimationTree: %s" % tree_path)

	var at: AnimationTree = tree_node
	if not at.tree_root is AnimationNodeStateMachine:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "AnimationTree root is not an AnimationNodeStateMachine")

	var sm: AnimationNodeStateMachine = at.tree_root
	var from_state: String = params.get("from_state", "")
	var to_state: String = params.get("to_state", "")
	var auto_advance: bool = params.get("auto_advance", false)

	if from_state.is_empty() or to_state.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "from_state and to_state are required")

	for state in [from_state, to_state]:
		if not (state in ["Start", "End"] or sm.has_node(state)):
			return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No state '%s' in the state machine: add_state it first" % state)

	var tr := AnimationNodeStateMachineTransition.new()
	tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO if auto_advance else AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED

	sm.add_transition(StringName(from_state), StringName(to_state), tr)

	return {
		"success": true,
		"from_state": from_state,
		"to_state": to_state,
		"auto_advance": auto_advance
	}


func scaffold_blend_tree(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var at := AnimationTree.new()
	at.name = params.get("node_name", "AnimationTreeBlend")
	var bt := AnimationNodeBlendTree.new()
	at.tree_root = bt

	var anim_player: String = params.get("anim_player_path", "")
	if not anim_player.is_empty():
		var player_ref: Variant = _child_node_path(scene_root, parent, anim_player, "anim_player_path")
		if player_ref is Dictionary:
			at.free()
			return player_ref
		at.anim_player = player_ref

	_add_to_scene(parent, at, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(at),
		"root_type": "AnimationNodeBlendTree"
	}


func get_tree_info(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var tree_path: String = params.get("tree_path", "")
	var tree_node: Node = _find_scene_node(scene_root, tree_path)
	if not tree_node is AnimationTree:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target node is not an AnimationTree: %s" % tree_path)

	var at: AnimationTree = tree_node
	var root_class := ""
	if at.tree_root != null:
		root_class = at.tree_root.get_class()

	return {
		"success": true,
		"tree_path": tree_path,
		"root_class": root_class,
		"anim_player": str(at.anim_player),
		"active": at.active
	}
