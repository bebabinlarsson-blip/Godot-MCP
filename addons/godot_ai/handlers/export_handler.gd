@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles project export presets inspection, build target validation,
## and headless export execution.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func list_presets(_params: Dictionary) -> Dictionary:
	var cfg_path := "res://export_presets.cfg"
	if not FileAccess.file_exists(cfg_path):
		return {
			"data": {
				"presets": [],
				"presets_count": 0,
				"config_file_exists": false,
			}
		}

	var config := ConfigFile.new()
	var err := config.load(cfg_path)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Failed to load export_presets.cfg: %d" % err)

	var presets: Array = []
	for section in config.get_sections():
		if section.ends_with(".options"):
			continue
		var name: String = config.get_value(section, "name", "")
		var platform: String = config.get_value(section, "platform", "")
		var export_path: String = config.get_value(section, "export_path", "")
		var runnable: bool = bool(config.get_value(section, "runnable", false))
		presets.append({
			"id": section,
			"name": name,
			"platform": platform,
			"export_path": export_path,
			"runnable": runnable,
		})

	return {
		"data": {
			"presets": presets,
			"presets_count": presets.size(),
			"config_file_exists": true,
		}
	}


func get_preset_info(params: Dictionary) -> Dictionary:
	var preset_name: String = params.get("preset_name", "")
	if preset_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "preset_name must be specified")

	var cfg_path := "res://export_presets.cfg"
	if not FileAccess.file_exists(cfg_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "export_presets.cfg does not exist")

	var config := ConfigFile.new()
	var err := config.load(cfg_path)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Failed to parse export_presets.cfg: %d" % err)

	var target_section := ""
	for section in config.get_sections():
		if section.ends_with(".options"):
			continue
		if config.get_value(section, "name", "") == preset_name:
			target_section = section
			break

	if target_section.is_empty():
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Preset not found: %s" % preset_name)

	var details: Dictionary = {}
	for key in config.get_section_keys(target_section):
		details[key] = config.get_value(target_section, key)

	var opt_section := target_section + ".options"
	var options: Dictionary = {}
	if config.has_section(opt_section):
		for key in config.get_section_keys(opt_section):
			options[key] = config.get_value(opt_section, key)

	return {
		"data": {
			"name": preset_name,
			"preset_id": target_section,
			"details": details,
			"options": options,
		}
	}


func run_export(params: Dictionary) -> Dictionary:
	var preset_name: String = params.get("preset_name", params.get("preset", ""))
	if preset_name.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "preset_name must be specified")
	var output_path: String = params.get("output_path", "")
	output_path = McpPathValidator.as_res(output_path)
	var output_path_err = McpPathValidator.write_error(output_path, "output_path")
	if output_path_err != null:
		return output_path_err
	var is_debug: bool = bool(params.get("debug", params.get("is_debug", false)))
	var missing := _missing_template(preset_name, is_debug)
	if not missing.is_empty():
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND,
			"Export template missing: %s. Install the export templates (Editor > Manage Export Templates)" % missing)
	var args := PackedStringArray(["--export-debug" if is_debug else "--export-release", preset_name])
	var target := output_path
	if target.is_empty():
		var presets: Variant = _read_presets()
		var index := -1 if presets == null else _find_preset(presets, preset_name)
		if index < 0:
			return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Preset not found: %s" % preset_name)
		target = str(presets[index].main.get("export_path", ""))
		if target.is_empty():
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
				"Preset '%s' has no export_path: pass output_path or set one with update_preset" % preset_name)
		if not target.is_absolute_path():
			target = "res://" + target
	else:
		args.append(ProjectSettings.globalize_path(output_path))
	## Godot does not create the target folder and fails the export without it.
	var folder := ProjectSettings.globalize_path(target.get_base_dir())
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)
		## A build inside the project would be imported and packed into the next export.
		if target.begins_with("res://") and target.get_base_dir() != "res://":
			FileAccess.open(folder.path_join(".gdignore"), FileAccess.WRITE)
	return _run_godot_deferred(_connection, params, args, float(params.get("timeout_sec", 600.0)), {
		"preset_name": preset_name, "output_path": target, "is_debug": is_debug, "_fail_on_exit": true,
	})


const _CFG_PATH := "res://export_presets.cfg"
const _PLATFORMS := {
	"windows": "Windows Desktop", "linux": "Linux", "macos": "macOS", "web": "Web", "android": "Android",
}
const _EDITOR_NOTE := "An editor that already had the project open reads export_presets.cfg again only after a restart"


func create_preset(params: Dictionary) -> Dictionary:
	var preset_name := str(params.get("preset_name", ""))
	var wanted := str(params.get("platform", "")).to_lower()
	var platform := ""
	for key: String in _PLATFORMS:
		if wanted == key or wanted == _PLATFORMS[key].to_lower():
			platform = _PLATFORMS[key]
	if preset_name.is_empty() or platform.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
			"'preset_name' is required and 'platform' must be one of: %s" % ", ".join(_PLATFORMS.values()))
	var presets: Variant = _read_presets()
	if presets == null:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "export_presets.cfg exists but cannot be parsed")
	if _find_preset(presets, preset_name) >= 0:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Preset '%s' already exists; use update_preset" % preset_name)
	var preset := {
		"main": {
			"name": preset_name, "platform": platform, "runnable": false, "advanced_options": false,
			"dedicated_server": false, "custom_features": "", "export_filter": "all_resources",
			"include_filter": "", "exclude_filter": "", "export_path": "",
			"encryption_include_filters": "", "encryption_exclude_filters": "", "encrypt_pck": false,
			"encrypt_directory": false, "script_export_mode": 2,
		},
		"options": {"custom_template/debug": "", "custom_template/release": ""},
	}
	var failed := _apply_preset_params(preset, params)
	if not failed.is_empty():
		return failed
	presets.append(preset)
	return _write_presets(presets, preset_name)


func update_preset(params: Dictionary) -> Dictionary:
	var preset_name := str(params.get("preset_name", ""))
	var presets: Variant = _read_presets()
	var index := -1 if presets == null else _find_preset(presets, preset_name)
	if index < 0:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Preset not found: %s" % preset_name)
	var new_name := str(params.get("new_name", ""))
	if not new_name.is_empty() and new_name != preset_name:
		if _find_preset(presets, new_name) >= 0:
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Preset '%s' already exists" % new_name)
		presets[index].main["name"] = new_name
	var failed := _apply_preset_params(presets[index], params)
	if not failed.is_empty():
		return failed
	return _write_presets(presets, str(presets[index].main["name"]))


func remove_preset(params: Dictionary) -> Dictionary:
	var preset_name := str(params.get("preset_name", ""))
	var presets: Variant = _read_presets()
	var index := -1 if presets == null else _find_preset(presets, preset_name)
	if index < 0:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Preset not found: %s" % preset_name)
	presets.remove_at(index)
	return _write_presets(presets, preset_name)


## Returns an error dictionary, or {} after applying the optional fields.
func _apply_preset_params(preset: Dictionary, params: Dictionary) -> Dictionary:
	var options: Variant = params.get("options", {})
	if not options is Dictionary:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "'options' must be an object")
	var export_path := str(params.get("export_path", ""))
	if not export_path.is_empty():
		var full := McpPathValidator.as_res(export_path)
		var path_err = McpPathValidator.write_error(full, "export_path")
		if path_err != null:
			return path_err
		preset.main["export_path"] = full.trim_prefix("res://")
	if params.get("runnable") != null:
		preset.main["runnable"] = bool(params.runnable)
	for key: String in options:
		var value: Variant = options[key]
		## JSON numbers arrive as floats; Godot's integer options must stay integers.
		preset.options[key] = int(value) if value is float and value == floorf(value) else value
	return {}


## Array of {"main": {}, "options": {}}; null when the file cannot be parsed.
func _read_presets() -> Variant:
	var presets: Array = []
	if not FileAccess.file_exists(_CFG_PATH):
		return presets
	var config := ConfigFile.new()
	if config.load(_CFG_PATH) != OK:
		return null
	for section in config.get_sections():
		if section.ends_with(".options"):
			continue
		var preset := {"main": {}, "options": {}}
		for key in config.get_section_keys(section):
			preset.main[key] = config.get_value(section, key)
		if config.has_section(section + ".options"):
			for key in config.get_section_keys(section + ".options"):
				preset.options[key] = config.get_value(section + ".options", key)
		presets.append(preset)
	return presets


static func _find_preset(presets: Array, preset_name: String) -> int:
	for i in presets.size():
		if presets[i].main.get("name", "") == preset_name:
			return i
	return -1


## Godot reads preset.0, preset.1, ... and stops at the first gap, so renumber.
func _write_presets(presets: Array, preset_name: String) -> Dictionary:
	var config := ConfigFile.new()
	for i in presets.size():
		for key: String in presets[i].main:
			config.set_value("preset.%d" % i, key, presets[i].main[key])
		for key: String in presets[i].options:
			config.set_value("preset.%d.options" % i, key, presets[i].options[key])
	var err := config.save(_CFG_PATH)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not write export_presets.cfg: %s" % error_string(err))
	return {"data": {"preset_name": preset_name, "presets_count": presets.size(), "undoable": false, "note": _EDITOR_NOTE}}


## The path of the export template this preset needs and does not have, or "".
func _missing_template(preset_name: String, is_debug: bool) -> String:
	var presets: Variant = _read_presets()
	var index := -1 if presets == null else _find_preset(presets, preset_name)
	if index < 0:
		return ""
	var options: Dictionary = presets[index].options
	var mode := "debug" if is_debug else "release"
	var custom := str(options.get("custom_template/" + mode, ""))
	if not custom.is_empty():
		return "" if FileAccess.file_exists(custom) else custom
	var arch := str(options.get("binary_format/architecture", "x86_64"))
	var file := ""
	match str(presets[index].main.get("platform", "")):
		"Windows Desktop":
			file = "windows_%s_%s.exe" % [mode, arch]
		"Linux":
			file = "linux_%s.%s" % [mode, arch]
		"macOS":
			file = "macos.zip"
		"Web":
			var parts := "web"
			if bool(options.get("variant/extensions_support", false)):
				parts += "_dlink"
			if not bool(options.get("variant/thread_support", false)):
				parts += "_nothreads"
			file = "%s_%s.zip" % [parts, mode]
		"Android":
			file = "android_source.zip" if bool(options.get("gradle_build/use_gradle_build", false)) else "android_%s.apk" % mode
		_:
			return ""
	var version := Engine.get_version_info()
	var folder := "%d.%d" % [version.major, version.minor]
	if version.patch > 0:
		folder += ".%d" % version.patch
	var full := EditorInterface.get_editor_paths().get_data_dir().path_join(
		"export_templates").path_join("%s.%s" % [folder, version.status]).path_join(file)
	return "" if FileAccess.file_exists(full) else full
