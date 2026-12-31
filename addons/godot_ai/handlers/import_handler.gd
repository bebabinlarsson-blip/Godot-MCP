@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

## Reads and changes a source asset's import options (`<asset>.import` [params]).

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")
const AnimationValues := preload("res://addons/godot_ai/handlers/animation_values.gd")


## Per-entry names under `_subresources`. Godot offers no way to list them and
## ignores misspelled ones, so a name outside this list gets a warning.
const SUBRESOURCE_OPTIONS := [
	"import/skip_import", "generate/physics", "generate/navmesh", "generate/occluder",
	"generate/shadow_meshes", "generate/lightmap_uv", "generate/lods",
	"physics/body_type", "physics/shape_type", "physics/physics_material_override", "physics/layer", "physics/mask",
	"save_to_file/enabled", "save_to_file/path", "save_to_file/keep_custom_tracks",
	"use_external/enabled", "use_external/path", "lods/normal_merge_angle", "settings/loop_mode", "slices/amount",
]
const SUBRESOURCE_PREFIXES := ["primitive/", "decomposition/", "mesh_instance/", "slice_", "slices/", "retarget/", "rest_pose/"]


func get_settings(params: Dictionary) -> Dictionary:
	var loaded := _load_sidecar(params)
	if loaded.has("error"):
		return loaded
	var config: ConfigFile = loaded.config
	var options := {}
	for key in config.get_section_keys("params"):
		options[key] = AnimationValues.serialize_value(config.get_value("params", key))
	return {"data": {
		"path": loaded.path,
		"importer": config.get_value("remap", "importer", ""),
		"type": config.get_value("remap", "type", ""),
		"options": options,
	}}


func set_settings(params: Dictionary) -> Dictionary:
	var options: Variant = params.get("options")
	if not options is Dictionary or options.is_empty():
		return ErrorCodes.make(ErrorCodes.MISSING_REQUIRED_PARAM, "'options' must be a non-empty object of import options")
	var loaded := _load_sidecar(params)
	if loaded.has("error"):
		return loaded
	var config: ConfigFile = loaded.config
	var path: String = loaded.path
	var valid := config.get_section_keys("params")
	var coerced := {}
	for key: String in options:
		if not valid.has(key):
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Unknown import option '%s' for the '%s' importer. Valid: %s" % [
				key, config.get_value("remap", "importer", ""), ", ".join(valid)])
		var current: Variant = config.get_value("params", key)
		var value: Variant = _coerce(options[key], current)
		if value == null:
			return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Import option '%s' expects %s, got %s" % [
				key, type_string(typeof(current)), JSON.stringify(options[key])])
		coerced[key] = value
	var warnings: Array[String] = []
	var root_type := str(coerced.get("nodes/root_type", ""))
	if not root_type.is_empty() and not _is_node_class(root_type):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "nodes/root_type '%s' is not a Node class" % root_type)
	if coerced.has("_subresources") and config.get_value("remap", "importer", "") == "scene":
		var subresource_error = _check_subresources(path, coerced["_subresources"], config.get_value("params", "_subresources", {}), warnings)
		if subresource_error != null:
			return subresource_error
	var before := FileAccess.get_file_as_string(path + ".import")
	var previous := {}
	for key: String in coerced:
		previous[key] = AnimationValues.serialize_value(config.get_value("params", key))
		config.set_value("params", key, coerced[key])
	var err := config.save(path + ".import")
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not write %s.import: %s" % [path, error_string(err)])
	var filesystem := EditorInterface.get_resource_filesystem()
	filesystem.reimport_files(PackedStringArray([path]))
	var after := ConfigFile.new()
	if after.load(path + ".import") != OK or not bool(after.get_value("remap", "valid", true)):
		var file := FileAccess.open(path + ".import", FileAccess.WRITE)
		file.store_string(before)
		file.close()
		filesystem.reimport_files(PackedStringArray([path]))
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Reimport of %s failed with these options; the old settings were restored" % path)
	var applied := {}
	for key: String in coerced:
		applied[key] = AnimationValues.serialize_value(after.get_value("params", key))
	var data := {"path": path, "options": applied, "previous": previous, "reimported": true, "undoable": false}
	if not warnings.is_empty():
		data["warnings"] = warnings
	return {"data": data}


static func _is_node_class(type_name: String) -> bool:
	if ClassDB.class_exists(type_name):
		return type_name == "Node" or ClassDB.is_parent_class(type_name, "Node")
	return ProjectSettings.get_global_class_list().any(func(c): return c["class"] == type_name)


## Refuses unknown sections and node paths; adds a warning for unknown names.
func _check_subresources(path: String, wanted: Dictionary, current: Dictionary, warnings: Array[String]) -> Variant:
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var root: Node = packed.instantiate() if packed != null else null
	var message := ""
	for section in wanted:
		if not section in ["nodes", "meshes", "materials", "animations"] or not wanted[section] is Dictionary:
			message = "Unknown _subresources section '%s'. Valid (each an object): nodes, meshes, materials, animations" % section
			break
		for entry: String in wanted[section]:
			if not wanted[section][entry] is Dictionary:
				message = "_subresources/%s/%s must be an object of options" % [section, entry]
			elif section == "nodes" and entry.begins_with("PATH:") and root != null \
					and not current.get("nodes", {}).has(entry) and not root.has_node(entry.trim_prefix("PATH:")):
				message = "No node '%s' in %s (PATH: is relative to the imported scene root)" % [entry, path]
			else:
				for option: String in wanted[section][entry]:
					if not option in SUBRESOURCE_OPTIONS and not SUBRESOURCE_PREFIXES.any(func(p): return option.begins_with(p)):
						warnings.append("'%s' is not an option name this tool knows; Godot ignores misspelled names silently" % option)
	if root != null:
		root.free()
	return null if message.is_empty() else ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, message)


func _load_sidecar(params: Dictionary) -> Dictionary:
	var path := McpPathValidator.as_res(str(params.get("path", "")))
	var path_err = McpPathValidator.write_error(path, "path")
	if path_err != null:
		return path_err
	if not FileAccess.file_exists(path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "File not found: %s" % path)
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path + ".import") or config.load(path + ".import") != OK or not config.has_section("params"):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND,
			"%s has no import options (not an imported asset, or not scanned yet: run filesystem_manage scan)" % path)
	return {"path": path, "config": config}


## The value in the type the option already has, or null when it does not fit.
static func _coerce(value: Variant, current: Variant) -> Variant:
	match typeof(current):
		TYPE_NIL:
			return value
		TYPE_BOOL:
			return value if value is bool else null
		TYPE_INT:
			return int(value) if (value is int or value is float) and float(value) == floorf(value) else null
		TYPE_FLOAT:
			return float(value) if value is int or value is float else null
		TYPE_STRING, TYPE_STRING_NAME:
			return value if value is String else null
		TYPE_VECTOR2:
			return McpJsonValues.parse_vector2(value)
		TYPE_VECTOR3:
			return McpJsonValues.parse_vector3(value)
		TYPE_COLOR:
			return McpJsonValues.parse_color(value)
		TYPE_DICTIONARY:
			return value if value is Dictionary else null
		TYPE_ARRAY:
			return value if value is Array else null
	return null
