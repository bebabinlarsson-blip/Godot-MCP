@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

## TileSet management — atlas inspection helpers.

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")


func _init() -> void:
	pass


## Query all occupied atlas tile positions for a single source.
##
## params:
##   tileset_path  — res:// path to the TileSet resource (required, non-empty)
##   source_id     — raw TileSet source id (required)
##
## Returns:
##   {"data": {"tiles": [{"col": int, "row": int}, ...], "count": int}}
##     on success (including empty sources, where tiles=[] and count=0)
##   ErrorCodes.make(code, message)  on any validation or load failure
##
## Error codes:
##   MISSING_REQUIRED_PARAM  — tileset_path absent/empty, or source_id absent
##   RESOURCE_NOT_FOUND      — ResourceLoader.exists(tileset_path) is false
##   WRONG_TYPE              — loaded resource is not a TileSet, or source is
##                             not a TileSetAtlasSource
##   VALUE_OUT_OF_RANGE      — source_id not present in TileSet
##
## This method is read-only: it never calls ResourceSaver or modifies any resource.
func get_atlas_tiles(params: Dictionary) -> Dictionary:
	var resolved := _resolve_atlas_source(params)
	if resolved.has("error"):
		return resolved
	var src: TileSetAtlasSource = resolved.src

	var tiles: Array = []
	for i in range(src.get_tiles_count()):
		var v: Vector2i = src.get_tile_id(i)
		tiles.append({"col": v.x, "row": v.y})

	return {"data": {"tiles": tiles, "count": tiles.size()}}


## Inspect atlas geometry and optional collision coverage without changing the resource.
## Collision is opt-in: many decorative tiles intentionally have no shape.
func diagnose(params: Dictionary) -> Dictionary:
	var path: String = str(params.get("tileset_path", ""))
	if path.is_empty():
		return ErrorCodes.make(ErrorCodes.MISSING_REQUIRED_PARAM, "tileset_path is required")
	var path_error = McpPathValidator.loadable_error(path, "tileset_path")
	if path_error != null:
		return path_error
	if not ResourceLoader.exists(path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "TileSet not found: %s" % path)
	var ts := load(path) as TileSet
	if ts == null:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource is not a TileSet: %s" % path)
	var max_findings := clampi(int(params.get("max_findings", 80)), 1, 200)
	var check_collision := bool(params.get("check_collision", false))
	var physics_layer := int(params.get("physics_layer", 0))
	if check_collision and (physics_layer < 0 or physics_layer >= ts.get_physics_layers_count()):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "physics_layer does not exist in this TileSet")
	var findings: Array = []
	var checked_tiles := 0
	var truncated := false
	for source_index in range(mini(ts.get_source_count(), 64)):
		var source_id := ts.get_source_id(source_index)
		var source := ts.get_source(source_id) as TileSetAtlasSource
		if source == null:
			continue
		if source.texture == null:
			findings.append({"code": "MISSING_TEXTURE", "source_id": source_id, "hint": "Assign an atlas texture."})
			continue
		var region := source.texture_region_size
		if region.x <= 0 or region.y <= 0:
			findings.append({"code": "INVALID_REGION_SIZE", "source_id": source_id, "hint": "Set a positive atlas region size."})
			continue
		var texture_size := source.texture.get_size()
		var stride := region + source.separation
		if stride.x <= 0 or stride.y <= 0:
			findings.append({"code": "INVALID_ATLAS_SPACING", "source_id": source_id, "hint": "Check atlas separation and region size."})
			continue
		var available := Vector2(float(texture_size.x) - float(source.margins.x) * 2.0, float(texture_size.y) - float(source.margins.y) * 2.0)
		if available.x < region.x or available.y < region.y or fmod(available.x + source.separation.x, stride.x) != 0.0 or fmod(available.y + source.separation.y, stride.y) != 0.0:
			findings.append({"code": "ATLAS_SIZE_MISMATCH", "source_id": source_id, "texture_size": {"x": texture_size.x, "y": texture_size.y}, "region_size": {"x": region.x, "y": region.y}, "hint": "Check texture dimensions, margins, separation and tile size."})
		if region != ts.tile_size:
			findings.append({"code": "REGION_DIFFERS_FROM_TILE_SIZE", "source_id": source_id, "hint": "Confirm this source intentionally uses a different pixel size."})
		for tile_index in range(source.get_tiles_count()):
			if checked_tiles >= 1000 or findings.size() >= max_findings:
				truncated = true
				break
			var coords := source.get_tile_id(tile_index)
			checked_tiles += 1
			var end := source.get_tile_texture_region(coords).end
			if end.x > texture_size.x or end.y > texture_size.y:
				findings.append({"code": "TILE_OUTSIDE_TEXTURE", "source_id": source_id, "col": coords.x, "row": coords.y, "hint": "Adjust atlas coordinates or texture dimensions."})
			if check_collision:
				var tile_data := source.get_tile_data(coords, 0)
				if tile_data != null and tile_data.get_collision_polygons_count(physics_layer) == 0:
					findings.append({"code": "NO_COLLISION", "source_id": source_id, "col": coords.x, "row": coords.y, "hint": "Add a polygon if this tile should block movement."})
		if truncated:
			break
	if ts.get_source_count() > 64:
		truncated = true
	return {"data": {"tileset_path": path, "source_count": ts.get_source_count(), "checked_tiles": checked_tiles, "findings": findings.slice(0, max_findings), "truncated": truncated or findings.size() > max_findings, "read_only": true}}


## Return the atlas texture of a TileSetAtlasSource as a Base64-encoded PNG.
##
## params:
##   tileset_path  — res:// path to the TileSet resource (required, non-empty)
##   source_id     — raw TileSet source id (required)
##   max_size      — optional int; if > 0, the image is scaled so its longest
##                   edge is at most max_size pixels (default 0 = full res)
##
## Returns:
##   {"data": {"image_base64": String, "width": int, "height": int,
##             "original_width": int, "original_height": int, "format": "png"}}
##     on success
##   ErrorCodes.make(code, message)  on any validation or load failure
##
## Error codes:
##   MISSING_REQUIRED_PARAM  — tileset_path absent/empty, or source_id absent
##   RESOURCE_NOT_FOUND      — ResourceLoader.exists(tileset_path) is false
##   WRONG_TYPE              — loaded resource is not a TileSet, or source is
##                             not a TileSetAtlasSource, or texture is null
##   VALUE_OUT_OF_RANGE      — source_id not present in TileSet
##
## This method is read-only: it never calls ResourceSaver or modifies anything.
func get_atlas_image(params: Dictionary) -> Dictionary:
	var resolved := _resolve_atlas_source(params)
	if resolved.has("error"):
		return resolved
	var source_id: int = resolved.source_id
	var src: TileSetAtlasSource = resolved.src

	var tex: Texture2D = src.texture
	if tex == null:
		return ErrorCodes.make(
			ErrorCodes.WRONG_TYPE,
			"Source %d has no texture assigned" % source_id
		)

	var img: Image = tex.get_image()
	if img == null:
		return ErrorCodes.make(
			ErrorCodes.WRONG_TYPE,
			"Could not retrieve image data from texture of source %d" % source_id
		)
	if img.is_compressed():
		var decompress_err := img.decompress()
		if decompress_err != OK:
			return ErrorCodes.make(
				ErrorCodes.INTERNAL_ERROR,
				"Could not decompress texture of source %d: %s" % [source_id, error_string(decompress_err)]
			)

	var original_width: int = img.get_width()
	var original_height: int = img.get_height()

	var max_size: int = params.get("max_size", 0)
	if max_size > 0:
		var longest_edge: int = max(original_width, original_height)
		if longest_edge > max_size:
			var scale: float = float(max_size) / float(longest_edge)
			var new_w: int = max(1, int(original_width * scale))
			var new_h: int = max(1, int(original_height * scale))
			img.resize(new_w, new_h, Image.INTERPOLATE_LANCZOS)

	var png_bytes: PackedByteArray = img.save_png_to_buffer()
	if png_bytes.is_empty():
		return ErrorCodes.make(
			ErrorCodes.INTERNAL_ERROR,
			"PNG encoding produced empty output for source %d" % source_id
		)
	var b64: String = Marshalls.raw_to_base64(png_bytes)

	return {
		"data": {
			"image_base64": b64,
			"width": img.get_width(),
			"height": img.get_height(),
			"original_width": original_width,
			"original_height": original_height,
			"format": "png",
		}
	}


## Generate an atlas TileSet resource (.tres) sliced from a texture.
## params: {texture_path, save_path, tile_width=16, tile_height=16, separation_x=0, separation_y=0, margin_x=0, margin_y=0}
func create_from_texture(params: Dictionary) -> Dictionary:
	var texture_path: String = params.get("texture_path", "")
	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if texture_path.is_empty():
		return ErrorCodes.make(ErrorCodes.MISSING_REQUIRED_PARAM, "Parameter 'texture_path' is required")
	if save_path.is_empty():
		return ErrorCodes.make(ErrorCodes.MISSING_REQUIRED_PARAM, "Parameter 'save_path' is required")

	var tex_err = McpPathValidator.loadable_error(texture_path, "texture_path")
	if tex_err != null: return tex_err
	if not ResourceLoader.exists(texture_path):
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Texture resource not found: %s" % texture_path)

	var tex = load(texture_path)
	if not tex is Texture2D:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource at '%s' is not a Texture2D" % texture_path)

	var tw: int = int(params.get("tile_width", 16))
	var th: int = int(params.get("tile_height", 16))
	var sep_x: int = int(params.get("separation_x", 0))
	var sep_y: int = int(params.get("separation_y", 0))
	var mar_x: int = int(params.get("margin_x", 0))
	var mar_y: int = int(params.get("margin_y", 0))

	if tw <= 0 or th <= 0:
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "tile_width and tile_height must be > 0")

	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tw, th)

	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(tw, th)
	src.separation = Vector2i(sep_x, sep_y)
	src.margins = Vector2i(mar_x, mar_y)

	var tex_w: int = tex.get_width()
	var tex_h: int = tex.get_height()
	var cols: int = maxi(1, int((tex_w - mar_x) / (tw + sep_x)))
	var rows: int = maxi(1, int((tex_h - mar_y) / (th + sep_y)))

	var total_tiles := 0
	for c in range(cols):
		for r in range(rows):
			src.create_tile(Vector2i(c, r))
			total_tiles += 1

	tileset.add_source(src, 0)

	var dir := save_path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)

	var save_err := ResourceSaver.save(tileset, save_path)
	if save_err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save TileSet to %s: %s" % [save_path, error_string(save_err)])

	return {"data": {
		"save_path": save_path,
		"source_id": 0,
		"tiles_count": total_tiles,
		"cols": cols,
		"rows": rows,
		"tile_size": {"width": tw, "height": th}
	}}


## Set collision shape for a tile in a TileSet resource.
## params: {tileset_path, source_id=0, atlas_col=0, atlas_row=0, shape_type="box"|"polygon", points=[...], physics_layer=0}
func create_collision_polygon(params: Dictionary) -> Dictionary:
	var resolved := _resolve_atlas_source(params)
	if resolved.has("error"):
		return resolved
	var source_id: int = resolved.source_id
	var src: TileSetAtlasSource = resolved.src
	var tileset_path: String = params.get("tileset_path", "")

	var ts: TileSet = load(tileset_path) as TileSet
	if ts == null:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource at '%s' is not a TileSet" % tileset_path)

	var physics_layer: int = int(params.get("physics_layer", 0))
	while ts.get_physics_layers_count() <= physics_layer:
		ts.add_physics_layer()

	var col: int = int(params.get("atlas_col", 0))
	var row: int = int(params.get("atlas_row", 0))
	var tile_coords := Vector2i(col, row)

	if not src.has_tile(tile_coords):
		src.create_tile(tile_coords)

	var tile_data: TileData = src.get_tile_data(tile_coords, 0)
	if tile_data == null:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Could not obtain TileData for tile at (%d, %d)" % [col, row])

	var shape_type: String = str(params.get("shape_type", "box")).to_lower()
	var poly_points := PackedVector2Array()

	if shape_type == "box":
		var tile_size: Vector2i = ts.tile_size

		var hx: float = tile_size.x / 2.0
		var hy: float = tile_size.y / 2.0
		poly_points.append(Vector2(-hx, -hy))
		poly_points.append(Vector2(hx, -hy))
		poly_points.append(Vector2(hx, hy))
		poly_points.append(Vector2(-hx, hy))
	else:
		var raw_points: Array = params.get("points", [])
		for pt in raw_points:
			if pt is Vector2:
				poly_points.append(pt)
			elif pt is Dictionary:
				poly_points.append(Vector2(float(pt.get("x", 0)), float(pt.get("y", 0))))
			elif pt is Array and pt.size() >= 2:
				poly_points.append(Vector2(float(pt[0]), float(pt[1])))

	if poly_points.size() < 3:
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "Collision polygon requires at least 3 points (got %d)" % poly_points.size())

	tile_data.add_collision_polygon(physics_layer)
	var poly_idx := tile_data.get_collision_polygons_count(physics_layer) - 1
	tile_data.set_collision_polygon_points(physics_layer, poly_idx, poly_points)

	var write_err = McpPathValidator.write_error(ts.resource_path, "tileset_path")
	if write_err != null:
		return write_err
	var save_err := ResourceSaver.save(ts, tileset_path)
	if save_err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save TileSet changes: %s" % error_string(save_err))

	return {"data": {
		"tileset_path": tileset_path,
		"source_id": source_id,
		"atlas_col": col,
		"atlas_row": row,
		"physics_layer": physics_layer,
		"polygon_index": poly_idx,
		"points_count": poly_points.size(),
		"shape_type": shape_type
	}}


## Scaffold terrain autotile peering bitmasks across an atlas region.
## params: {tileset_path, source_id=0, terrain_set=0, terrain_id=0, template="simple_box"|"kenney_3x3_minimal"|"rpgmaker_47", offset_col=0, offset_row=0}
func scaffold_terrain_bitmasks(params: Dictionary) -> Dictionary:
	var resolved := _resolve_atlas_source(params)
	if resolved.has("error"):
		return resolved
	var source_id: int = resolved.source_id
	var src: TileSetAtlasSource = resolved.src
	var tileset_path: String = params.get("tileset_path", "")

	var ts: TileSet = load(tileset_path) as TileSet
	if ts == null:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Resource at '%s' is not a TileSet" % tileset_path)

	var terrain_set: int = int(params.get("terrain_set", 0))
	var terrain_id: int = int(params.get("terrain_id", params.get("terrain", 0)))
	var template: String = str(params.get("template", "simple_box")).to_lower().strip_edges()
	var offset_col: int = int(params.get("atlas_offset_col", params.get("offset_col", 0)))
	var offset_row: int = int(params.get("atlas_offset_row", params.get("offset_row", 0)))

	while ts.get_terrain_sets_count() <= terrain_set:
		ts.add_terrain_set()
	while ts.get_terrains_count(terrain_set) <= terrain_id:
		ts.add_terrain(terrain_set)

	var template_map: Array[Dictionary] = []
	match template:
		"simple_box":
			template_map = [
				{"col": 0, "row": 0, "bits": [0, 1, 2]},
				{"col": 1, "row": 0, "bits": [0, 1, 2, 3, 4]},
				{"col": 2, "row": 0, "bits": [2, 3, 4]},
				{"col": 0, "row": 1, "bits": [6, 7, 0, 1, 2]},
				{"col": 1, "row": 1, "bits": [0, 1, 2, 3, 4, 5, 6, 7]},
				{"col": 2, "row": 1, "bits": [6, 5, 4, 3, 2]},
				{"col": 0, "row": 2, "bits": [6, 7, 0]},
				{"col": 1, "row": 2, "bits": [4, 5, 6, 7, 0]},
				{"col": 2, "row": 2, "bits": [6, 5, 4]},
			]
		"kenney_3x3_minimal":
			template_map = [
				{"col": 0, "row": 0, "bits": [0, 1, 2]},
				{"col": 1, "row": 0, "bits": [0, 1, 2, 3, 4]},
				{"col": 2, "row": 0, "bits": [2, 3, 4]},
				{"col": 3, "row": 0, "bits": [2]},
				{"col": 0, "row": 1, "bits": [6, 7, 0, 1, 2]},
				{"col": 1, "row": 1, "bits": [0, 1, 2, 3, 4, 5, 6, 7]},
				{"col": 2, "row": 1, "bits": [6, 5, 4, 3, 2]},
				{"col": 3, "row": 1, "bits": [6, 2]},
				{"col": 0, "row": 2, "bits": [6, 7, 0]},
				{"col": 1, "row": 2, "bits": [4, 5, 6, 7, 0]},
				{"col": 2, "row": 2, "bits": [6, 5, 4]},
				{"col": 3, "row": 2, "bits": [6]},
				{"col": 0, "row": 3, "bits": [0]},
				{"col": 1, "row": 3, "bits": [4, 0]},
				{"col": 2, "row": 3, "bits": [4]},
				{"col": 3, "row": 3, "bits": []},
			]
		"rpgmaker_47":
			template_map = [
				{"col": 0, "row": 0, "bits": [0, 1, 2]},
				{"col": 1, "row": 0, "bits": [0, 1, 2, 3, 4]},
				{"col": 2, "row": 0, "bits": [2, 3, 4]},
				{"col": 0, "row": 1, "bits": [6, 7, 0, 1, 2]},
				{"col": 1, "row": 1, "bits": [0, 1, 2, 3, 4, 5, 6, 7]},
				{"col": 2, "row": 1, "bits": [6, 5, 4, 3, 2]},
				{"col": 0, "row": 2, "bits": [6, 7, 0]},
				{"col": 1, "row": 2, "bits": [4, 5, 6, 7, 0]},
				{"col": 2, "row": 2, "bits": [6, 5, 4]},
				{"col": 3, "row": 0, "bits": [2]},
				{"col": 3, "row": 1, "bits": [6, 2]},
				{"col": 3, "row": 2, "bits": [6]},
				{"col": 0, "row": 3, "bits": [0]},
				{"col": 1, "row": 3, "bits": [4, 0]},
				{"col": 2, "row": 3, "bits": [4]},
				{"col": 3, "row": 3, "bits": []},
				{"col": 4, "row": 0, "bits": [0, 1, 2, 3, 4, 6, 7]},
				{"col": 5, "row": 0, "bits": [0, 1, 2, 3, 4, 5, 6]},
				{"col": 4, "row": 1, "bits": [0, 2, 4, 5, 6, 7]},
				{"col": 5, "row": 1, "bits": [0, 1, 2, 4, 5, 6]},
			]
		_:
			var custom_tiles: Array = params.get("tiles", params.get("bitmasks", []))
			if not custom_tiles.is_empty():
				for item in custom_tiles:
					if item is Dictionary:
						template_map.append(item)
			else:
				return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "Unknown template '%s'. Valid: simple_box, kenney_3x3_minimal, rpgmaker_47" % template)

	var configured_count := 0
	for entry in template_map:
		var c: int = int(entry.get("col", 0)) + offset_col
		var r: int = int(entry.get("row", 0)) + offset_row
		var coords := Vector2i(c, r)
		if not src.has_tile(coords):
			src.create_tile(coords)
		var tile_data: TileData = src.get_tile_data(coords, 0)
		if tile_data == null:
			continue
		tile_data.set_terrain_set(terrain_set)
		tile_data.set_terrain(terrain_id)
		for b in range(8):
			tile_data.set_terrain_peering_bit(b, -1)
		var bits: Array = entry.get("bits", [])
		for b in bits:
			tile_data.set_terrain_peering_bit(int(b), terrain_id)
		configured_count += 1

	var write_err = McpPathValidator.write_error(ts.resource_path, "tileset_path")
	if write_err != null:
		return write_err
	var save_err := ResourceSaver.save(ts, tileset_path)
	if save_err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save TileSet terrain configuration: %s" % error_string(save_err))

	return {"data": {
		"tileset_path": tileset_path,
		"source_id": source_id,
		"terrain_set": terrain_set,
		"terrain_id": terrain_id,
		"template": template,
		"tiles_configured": configured_count,
		"offset": {"col": offset_col, "row": offset_row}
	}}


func _resolve_atlas_source(params: Dictionary) -> Dictionary:
	var tileset_path: String = params.get("tileset_path", "")
	if tileset_path.is_empty():
		return ErrorCodes.make(
			ErrorCodes.MISSING_REQUIRED_PARAM,
			"'tileset_path' parameter is required and must not be empty"
		)

	if not params.has("source_id"):
		return ErrorCodes.make(
			ErrorCodes.MISSING_REQUIRED_PARAM,
			"'source_id' parameter is required"
		)

	var tileset_path_err = McpPathValidator.loadable_error(tileset_path, "tileset_path")
	if tileset_path_err != null:
		return tileset_path_err

	if not ResourceLoader.exists(tileset_path):
		return ErrorCodes.make(
			ErrorCodes.RESOURCE_NOT_FOUND,
			"TileSet resource not found: %s" % tileset_path
		)

	var ts = load(tileset_path)
	if not ts is TileSet:
		var loaded_type := "null" if ts == null else ts.get_class()
		return ErrorCodes.make(
			ErrorCodes.WRONG_TYPE,
			"Resource at '%s' is not a TileSet (got %s)" % [tileset_path, loaded_type]
		)

	var source_id: int = int(params.get("source_id", -999))
	if source_id < 0 or not ts.has_source(source_id):
		return ErrorCodes.make(
			ErrorCodes.VALUE_OUT_OF_RANGE,
			"source_id %d does not exist in TileSet" % source_id
		)

	var src = ts.get_source(source_id)
	if not src is TileSetAtlasSource:
		var source_type: String = "null" if src == null else src.get_class()
		return ErrorCodes.make(
			ErrorCodes.WRONG_TYPE,
			"Source %d is not a TileSetAtlasSource (got %s)" % [source_id, source_type]
		)

	return {
		"source_id": source_id,
		"src": src,
	}


const _DATA_TYPES := {
	"bool": TYPE_BOOL, "int": TYPE_INT, "float": TYPE_FLOAT, "string": TYPE_STRING,
	"vector2": TYPE_VECTOR2, "vector2i": TYPE_VECTOR2I, "color": TYPE_COLOR,
}
const _PEERING_BITS := {
	"right_side": TileSet.CELL_NEIGHBOR_RIGHT_SIDE,
	"bottom_right_corner": TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	"bottom_side": TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,
	"bottom_left_corner": TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
	"left_side": TileSet.CELL_NEIGHBOR_LEFT_SIDE,
	"top_left_corner": TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER,
	"top_side": TileSet.CELL_NEIGHBOR_TOP_SIDE,
	"top_right_corner": TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
}


func add_custom_data_layer(params: Dictionary) -> Dictionary:
	var tileset_path := str(params.get("tileset_path", ""))
	var path_err = McpPathValidator.write_error(tileset_path, "tileset_path")
	if path_err != null:
		return path_err
	var layer_name := str(params.get("name", ""))
	var type_name := str(params.get("type", "")).to_lower()
	if layer_name.is_empty() or not _DATA_TYPES.has(type_name):
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
			"'name' is required and 'type' must be one of: %s" % ", ".join(_DATA_TYPES.keys()))
	var tileset: Resource = load(tileset_path) if ResourceLoader.exists(tileset_path) else null
	if not tileset is TileSet:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "TileSet resource not found: %s" % tileset_path)
	if tileset.get_custom_data_layer_by_name(layer_name) >= 0:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Custom data layer '%s' already exists" % layer_name)
	var layer: int = tileset.get_custom_data_layers_count()
	tileset.add_custom_data_layer()
	tileset.set_custom_data_layer_name(layer, layer_name)
	tileset.set_custom_data_layer_type(layer, _DATA_TYPES[type_name])
	var err := ResourceSaver.save(tileset, tileset_path)
	if err != OK:
		tileset.remove_custom_data_layer(layer)
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save TileSet: %s" % error_string(err))
	return {"data": {"tileset_path": tileset_path, "layer": layer, "name": layer_name, "type": type_name, "undoable": false}}


func set_tile_data(params: Dictionary) -> Dictionary:
	var tileset_path := str(params.get("tileset_path", ""))
	var path_err = McpPathValidator.write_error(tileset_path, "tileset_path")
	if path_err != null:
		return path_err
	var found := _resolve_tile(params)
	if found.has("error"):
		return found
	var tileset: TileSet = found.tileset
	var tile: TileData = found.tile
	var custom: Variant = params.get("custom_data", {})
	var bits: Variant = params.get("peering_bits", {})
	if not custom is Dictionary or not bits is Dictionary:
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "custom_data and peering_bits must be objects")
	var values := {}
	for layer_name: String in custom:
		var layer := tileset.get_custom_data_layer_by_name(layer_name)
		if layer < 0:
			var names: Array = []
			for i in tileset.get_custom_data_layers_count():
				names.append(tileset.get_custom_data_layer_name(i))
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
				"No custom data layer '%s'. Valid: %s" % [layer_name, ", ".join(names)])
		var value: Variant = _coerce_data(custom[layer_name], tileset.get_custom_data_layer_type(layer))
		if value == null:
			return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "custom_data '%s' expects %s" % [
				layer_name, type_string(tileset.get_custom_data_layer_type(layer))])
		values[layer] = value
	var has_terrain: bool = params.get("terrain_set") != null
	var terrain_set := int(params.get("terrain_set", -1)) if has_terrain else tile.terrain_set
	var terrain := int(params.get("terrain", -1)) if params.get("terrain") != null else -1
	if (params.get("terrain") != null or not bits.is_empty()) and terrain_set < 0:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Pass terrain_set to set terrain on this tile")
	if has_terrain and terrain_set > tileset.get_terrain_sets_count():
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE,
			"terrain_set may be at most %d (that adds a new one)" % tileset.get_terrain_sets_count())
	var terrain_count := tileset.get_terrains_count(terrain_set) if terrain_set >= 0 and terrain_set < tileset.get_terrain_sets_count() else 0
	var highest := terrain
	for bit_name: String in bits:
		if not _PEERING_BITS.has(bit_name):
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS,
				"Unknown peering bit '%s'. Valid: %s" % [bit_name, ", ".join(_PEERING_BITS.keys())])
		highest = maxi(highest, int(bits[bit_name]))
	if highest > terrain_count:
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "terrain may be at most %d (that adds a new one)" % terrain_count)

	for layer: int in values:
		tile.set_custom_data_by_layer_id(layer, values[layer])
	if has_terrain:
		if terrain_set == tileset.get_terrain_sets_count():
			tileset.add_terrain_set()
		if highest >= 0 and highest == tileset.get_terrains_count(terrain_set):
			tileset.add_terrain(terrain_set)
		tile.terrain_set = terrain_set
	if params.get("terrain") != null:
		tile.terrain = terrain
	var skipped: Array = []
	for bit_name: String in bits:
		if tile.is_valid_terrain_peering_bit(_PEERING_BITS[bit_name]):
			tile.set_terrain_peering_bit(_PEERING_BITS[bit_name], int(bits[bit_name]))
		else:
			skipped.append(bit_name)
	var err := ResourceSaver.save(tileset, tileset_path)
	if err != OK:
		return ErrorCodes.make(ErrorCodes.INTERNAL_ERROR, "Failed to save TileSet: %s" % error_string(err))
	var data := _describe_tile(tileset, tile)
	data.merge({"tileset_path": tileset_path, "invalid_peering_bits": skipped, "undoable": false})
	return {"data": data}


func get_tile_data(params: Dictionary) -> Dictionary:
	var found := _resolve_tile(params)
	if found.has("error"):
		return found
	var data := _describe_tile(found.tileset, found.tile)
	data["tileset_path"] = str(params.get("tileset_path", ""))
	return {"data": data}


func _resolve_tile(params: Dictionary) -> Dictionary:
	var resolved := _resolve_atlas_source(params)
	if resolved.has("error"):
		return resolved
	var coords := Vector2i(int(params.get("atlas_col", 0)), int(params.get("atlas_row", 0)))
	var source: TileSetAtlasSource = resolved.src
	if not source.has_tile(coords):
		return ErrorCodes.make(ErrorCodes.VALUE_OUT_OF_RANGE, "No tile at atlas position %d,%d" % [coords.x, coords.y])
	return {"tileset": load(str(params.get("tileset_path"))), "tile": source.get_tile_data(coords, 0)}


static func _describe_tile(tileset: TileSet, tile: TileData) -> Dictionary:
	var custom := {}
	for layer in tileset.get_custom_data_layers_count():
		var value: Variant = tile.get_custom_data_by_layer_id(layer)
		if value is Vector2 or value is Vector2i:
			value = [value.x, value.y]
		elif value is Color:
			value = [value.r, value.g, value.b, value.a]
		custom[tileset.get_custom_data_layer_name(layer)] = value
	var bits := {}
	for bit_name: String in _PEERING_BITS:
		if tile.terrain_set >= 0 and tile.is_valid_terrain_peering_bit(_PEERING_BITS[bit_name]):
			bits[bit_name] = tile.get_terrain_peering_bit(_PEERING_BITS[bit_name])
	var polygons: Array = []
	for layer in tileset.get_physics_layers_count():
		polygons.append(tile.get_collision_polygons_count(layer))
	return {"custom_data": custom, "terrain_set": tile.terrain_set, "terrain": tile.terrain,
		"peering_bits": bits, "collision_polygons_per_physics_layer": polygons}


static func _coerce_data(value: Variant, type: int) -> Variant:
	match type:
		TYPE_BOOL:
			return value if value is bool else null
		TYPE_INT:
			return int(value) if (value is int or value is float) and float(value) == floorf(value) else null
		TYPE_FLOAT:
			return float(value) if value is int or value is float else null
		TYPE_STRING:
			return value if value is String else null
		TYPE_COLOR:
			return McpJsonValues.parse_color(value)
	var vector: Variant = McpJsonValues.parse_vector2(value)
	return Vector2i(vector) if type == TYPE_VECTOR2I and vector != null else vector
