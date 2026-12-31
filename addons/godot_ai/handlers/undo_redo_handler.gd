@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles EditorUndoRedoManager history introspection and undo/redo execution.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


## EditorUndoRedoManager keeps one history per scene; the edited scene's is the
## one Ctrl+Z acts on.
func _scene_history() -> UndoRedo:
	var scene_root := _get_scene_root()
	if _undo_redo == null or scene_root == null:
		return null
	return _undo_redo.get_history_undo_redo(_undo_redo.get_object_history_id(scene_root))


func get_history(_params: Dictionary) -> Dictionary:
	var history := _scene_history()
	if history == null:
		return {"data": {"available": false, "current_action_name": "", "has_undo": false, "has_redo": false}}
	return {
		"data": {
			"available": true,
			"current_action_name": history.get_current_action_name(),
			"has_undo": history.has_undo(),
			"has_redo": history.has_redo(),
			"action_count": history.get_history_count(),
		}
	}


func undo(_params: Dictionary) -> Dictionary:
	var history := _scene_history()
	if history == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open, so there is no undo history")
	if not history.has_undo():
		return {"data": {"undone": false, "message": "Nothing to undo in the edited scene"}}
	var action_name := history.get_current_action_name()
	return {"data": {"undone": history.undo(), "action_name": action_name}}


func redo(_params: Dictionary) -> Dictionary:
	var history := _scene_history()
	if history == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open, so there is no undo history")
	if not history.has_redo():
		return {"data": {"redone": false, "message": "Nothing to redo in the edited scene"}}
	var redone := history.redo()
	return {"data": {"redone": redone, "action_name": history.get_current_action_name()}}
