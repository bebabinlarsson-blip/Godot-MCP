@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles low-level networking components (TCP, UDP, WebSocket) and interface queries.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func scaffold_tcp_server(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var node := Node.new()
	node.name = params.get("node_name", "TcpServer")
	node.set_meta("network_type", "tcp_server")
	node.set_meta("port", int(params.get("port", 8080)))
	node.set_meta("bind_address", str(params.get("bind_address", "*")))

	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"port": params.get("port", 8080),
		"bind_address": params.get("bind_address", "*")
	}


func scaffold_websocket_peer(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var node := Node.new()
	node.name = params.get("node_name", "WebSocketClient")
	node.set_meta("network_type", "websocket_peer")
	node.set_meta("url", str(params.get("url", "")))

	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"url": params.get("url", "")
	}


func scaffold_udp_peer(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "No edited scene root available")

	var parent_path: String = params.get("parent_path", "")
	var parent: Node = _find_scene_node(scene_root, parent_path)
	if parent == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Parent node not found: %s" % parent_path)

	var node := Node.new()
	node.name = params.get("node_name", "UdpPeer")
	node.set_meta("network_type", "udp_peer")
	node.set_meta("port", int(params.get("port", 9000)))

	_add_to_scene(parent, node, scene_root)

	return {
		"success": true,
		"undoable": true,
		"node_path": _scene_path(node),
		"port": params.get("port", 9000)
	}


func get_network_interfaces(params: Dictionary) -> Dictionary:
	# IP.get_local_addresses() returns PackedStringArray in Godot 4. Assigning
	# it to Array raises a runtime type error and leaves the MCP dispatcher with
	# a malformed result instead of the interface list.
	var addresses: PackedStringArray = IP.get_local_addresses()
	var interfaces: Array = IP.get_local_interfaces()
	return {
		"success": true,
		"local_addresses": addresses,
		"interfaces": interfaces
	}
