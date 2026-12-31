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
	return _step(false)


func redo(_params: Dictionary) -> Dictionary:
	return _step(true)


## Press the editor's own Scene > Undo / Redo. EditorUndoRedoManager exposes no
## undo() to scripts, and driving its UndoRedo objects directly leaves the
## editor's bookkeeping (and the unsaved marker) behind: the next save then logs
## "Inconsistent redo history". Like Ctrl+Z, this takes the newest action of the
## edited scene's history or the global (project-wide) one.
func _step(forward: bool) -> Dictionary:
	var scene_history := _scene_history()
	if scene_history == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open, so there is no undo history")
	var done_key := "redone" if forward else "undone"
	var histories: Array[UndoRedo] = [scene_history, _undo_redo.get_history_undo_redo(EditorUndoRedoManager.GLOBAL_HISTORY)]
	var possible := histories.any(func(h: UndoRedo) -> bool: return h.has_redo() if forward else h.has_undo())
	if not possible:
		return {"data": {done_key: false, "message": "Nothing to %s in the edited scene" % ("redo" if forward else "undo")}}
	var versions := histories.map(func(h: UndoRedo) -> int: return h.get_version())
	var names := histories.map(func(h: UndoRedo) -> String: return h.get_current_action_name())
	if not _press_menu_item("ui_redo" if forward else "ui_undo"):
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "This Godot version has no reachable Undo/Redo menu item; use the editor's shortcut")
	for i in histories.size():
		if histories[i].get_version() != versions[i]:
			return {"data": {done_key: true, "action_name": histories[i].get_current_action_name() if forward else names[i]}}
	return {"data": {done_key: false, "message": "The editor did not run it (it refuses while a mouse button is held)"}}


## The menu item is found by its shortcut object, so the editor's language and
## remapped keys do not matter.
func _press_menu_item(shortcut_path: String) -> bool:
	var settings := EditorInterface.get_editor_settings()
	if not settings.has_method("get_shortcut"):
		return false
	var shortcut: Variant = settings.call("get_shortcut", shortcut_path)
	if shortcut == null:
		return false
	var pending: Array[Node] = [EditorInterface.get_base_control().get_parent()]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is PopupMenu:
			for index in node.item_count:
				if node.get_item_shortcut(index) == shortcut:
					node.id_pressed.emit(node.get_item_id(index))
					return true
		pending.append_array(node.get_children(true))
	return false
