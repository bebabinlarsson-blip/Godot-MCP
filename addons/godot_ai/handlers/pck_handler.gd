@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles PCK package creation and dynamic mounting via ProjectSettings.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_pck(params: Dictionary) -> Dictionary:
	var pck_path: String = params.get("pck_path", "")
	pck_path = McpPathValidator.as_res(pck_path)
	var pck_path_err = McpPathValidator.write_error(pck_path, "pck_path")
	if pck_path_err != null:
		return pck_path_err
	var files: Array = params.get("files", [])
	var alignment: int = int(params.get("alignment", 32))

	if pck_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "pck_path is required")


	if files.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "files is empty: nothing to pack into %s" % pck_path)

	var sources: Array[String] = []
	var missing: Array[String] = []
	for f in files:
		var source := McpPathValidator.as_res(str(f))
		var source_err = McpPathValidator.read_error(source, "files")
		if source_err != null:
			return source_err
		if not FileAccess.file_exists(source):
			missing.append(source)
		sources.append(source)
	if not missing.is_empty():
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "files not found, no pack written: %s" % ", ".join(missing))

	## Pack beside the target and rename, so a failure leaves no half-written
	## pack and keeps any pack already at pck_path.
	var partial := pck_path + ".partial"
	var packer := PCKPacker.new()
	var err := packer.pck_start(partial, alignment)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to start PCKPacker for: %s (code %d)" % [pck_path, err])

	var failed := ""
	for source in sources:
		err = packer.add_file(source, source)
		if err != OK:
			failed = "Failed to pack %s (code %d)" % [source, err]
			break
	if failed.is_empty():
		err = packer.flush()
		if err != OK:
			failed = "Failed to flush pack %s (code %d)" % [pck_path, err]
	packer = null
	if failed.is_empty():
		err = DirAccess.rename_absolute(partial, pck_path)
		if err != OK:
			failed = "Failed to write %s (code %d)" % [pck_path, err]
	if not failed.is_empty():
		DirAccess.remove_absolute(partial)
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, failed)

	return {
		"success": true,
		"pck_path": pck_path,
		"packed_files": sources.size()
	}


func load_pck(params: Dictionary) -> Dictionary:
	var pck_path: String = params.get("pck_path", "")
	pck_path = McpPathValidator.as_res(pck_path)
	var pck_path_err = McpPathValidator.read_error(pck_path, "pck_path")
	if pck_path_err != null:
		return pck_path_err
	var replace_files: bool = params.get("replace_files", true)

	if pck_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "pck_path is required")


	if not ProjectSettings.load_resource_pack(pck_path, replace_files):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND,
			"Could not load resource pack %s: missing, not a pack, or refused by the editor (the Godot editor does not load packs)" % pck_path)
	return {
		"success": true,
		"pck_path": pck_path,
		"replace_files": replace_files
	}


func inspect_pck(params: Dictionary) -> Dictionary:
	var pck_path: String = params.get("pck_path", "")
	pck_path = McpPathValidator.as_res(pck_path)
	var pck_path_err = McpPathValidator.read_error(pck_path, "pck_path")
	if pck_path_err != null:
		return pck_path_err

	if pck_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "pck_path is required")


	var f := FileAccess.open(pck_path, FileAccess.READ)
	if f == null:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "pck_path not found or unreadable: %s" % pck_path)
	var file_size := f.get_length()
	## "GDPC" opens a pack, and closes one appended to an executable.
	var is_pack := false
	if file_size >= 4:
		is_pack = f.get_32() == 0x43504447
		if not is_pack:
			f.seek(file_size - 4)
			is_pack = f.get_32() == 0x43504447
	f.close()
	if not is_pack:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "pck_path is not a PCK file: %s" % pck_path)

	return {
		"success": true,
		"pck_path": pck_path,
		"exists": true,
		"size_bytes": file_size
	}
