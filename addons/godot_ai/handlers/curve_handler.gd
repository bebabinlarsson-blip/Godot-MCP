@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")
const McpResourceIO := preload("res://addons/godot_ai/utils/resource_io.gd")

## Handles Curves (1D, 2D, 3D), Gradients, and GradientTextures.

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager = null, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func create_curve_1d(params: Dictionary) -> Dictionary:
	var curve := Curve.new()
	curve.min_value = float(params.get("min_value", 0.0))
	curve.max_value = float(params.get("max_value", 1.0))

	var points: Array = params.get("points", [[0.0, 0.0], [1.0, 1.0]])
	curve.clear_points()
	for pt in points:
		if pt is Array and pt.size() >= 2:
			var pos := Vector2(float(pt[0]), float(pt[1]))
			var left_tangent: float = float(pt[2]) if pt.size() > 2 else 0.0
			var right_tangent: float = float(pt[3]) if pt.size() > 3 else 0.0
			curve.add_point(pos, left_tangent, right_tangent)

	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if not save_path.is_empty():
		var err := McpResourceIO.guarded_save(curve, save_path, _connection)
		if err != OK:
			return {"error": "Failed to save Curve to %s (code %d)" % [save_path, err]}

	return {
		"status": "ok",
		"point_count": curve.point_count,
		"min_value": curve.min_value,
		"max_value": curve.max_value,
		"save_path": save_path,
	}


func create_curve_2d(params: Dictionary) -> Dictionary:
	var curve := Curve2D.new()
	var points: Array = params.get("points", [[0.0, 0.0], [100.0, 100.0]])
	var in_tangents: Array = params.get("in_tangents", [])
	var out_tangents: Array = params.get("out_tangents", [])

	for i in range(points.size()):
		var pt = points[i]
		if pt is Array and pt.size() >= 2:
			var pos := Vector2(float(pt[0]), float(pt[1]))
			var in_tan := Vector2.ZERO
			var out_tan := Vector2.ZERO
			if i < in_tangents.size() and in_tangents[i] is Array and in_tangents[i].size() >= 2:
				in_tan = Vector2(float(in_tangents[i][0]), float(in_tangents[i][1]))
			if i < out_tangents.size() and out_tangents[i] is Array and out_tangents[i].size() >= 2:
				out_tan = Vector2(float(out_tangents[i][0]), float(out_tangents[i][1]))
			curve.add_point(pos, in_tan, out_tan)
		else:
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Each point needs 2 numbers, got %s" % JSON.stringify(pt))

	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if not save_path.is_empty():
		var err := McpResourceIO.guarded_save(curve, save_path, _connection)
		if err != OK:
			return {"error": "Failed to save Curve2D to %s (code %d)" % [save_path, err]}

	return {
		"status": "ok",
		"point_count": curve.point_count,
		"save_path": save_path,
	}


func create_curve_3d(params: Dictionary) -> Dictionary:
	var curve := Curve3D.new()
	var points: Array = params.get("points", [[0.0, 0.0, 0.0], [0.0, 5.0, 10.0]])
	var in_tangents: Array = params.get("in_tangents", [])
	var out_tangents: Array = params.get("out_tangents", [])

	for i in range(points.size()):
		var pt = points[i]
		if pt is Array and pt.size() >= 3:
			var pos := Vector3(float(pt[0]), float(pt[1]), float(pt[2]))
			var in_tan := Vector3.ZERO
			var out_tan := Vector3.ZERO
			if i < in_tangents.size() and in_tangents[i] is Array and in_tangents[i].size() >= 3:
				in_tan = Vector3(float(in_tangents[i][0]), float(in_tangents[i][1]), float(in_tangents[i][2]))
			if i < out_tangents.size() and out_tangents[i] is Array and out_tangents[i].size() >= 3:
				out_tan = Vector3(float(out_tangents[i][0]), float(out_tangents[i][1]), float(out_tangents[i][2]))
			curve.add_point(pos, in_tan, out_tan)

	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if not save_path.is_empty():
		var err := McpResourceIO.guarded_save(curve, save_path, _connection)
		if err != OK:
			return {"error": "Failed to save Curve3D to %s (code %d)" % [save_path, err]}

	return {
		"status": "ok",
		"point_count": curve.point_count,
		"save_path": save_path,
	}


func create_gradient(params: Dictionary) -> Dictionary:
	var gradient := Gradient.new()
	var offsets: Array = params.get("offsets", [0.0, 1.0])
	var colors: Array = params.get("colors", ["#000000", "#ffffff"])

	var count: int = mini(offsets.size(), colors.size())
	if count > 0:
		var packed_offsets := PackedFloat32Array()
		var packed_colors := PackedColorArray()
		for i in range(count):
			packed_offsets.append(float(offsets[i]))
			packed_colors.append(Color.from_string(str(colors[i]), Color.WHITE))
		gradient.offsets = packed_offsets
		gradient.colors = packed_colors

	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if not save_path.is_empty():
		var err := McpResourceIO.guarded_save(gradient, save_path, _connection)
		if err != OK:
			return {"error": "Failed to save Gradient to %s (code %d)" % [save_path, err]}

	return {
		"status": "ok",
		"point_count": gradient.get_point_count(),
		"save_path": save_path,
	}


func create_gradient_texture(params: Dictionary) -> Dictionary:
	var gradient: Gradient = null
	var gradient_path: String = params.get("gradient_path", "")
	var gradient_path_err = McpPathValidator.resource_error(gradient_path, "gradient_path", "Gradient")
	if gradient_path_err != null:
		return gradient_path_err
	if not gradient_path.is_empty() and ResourceLoader.exists(gradient_path):
		gradient = load(gradient_path) as Gradient

	if gradient == null:
		gradient = Gradient.new()

	var is_2d: bool = params.get("is_2d", false)
	var width_val: int = int(params.get("width", 256))
	var height_val: int = int(params.get("height", 256))

	var tex: Resource
	if is_2d:
		var tex2d := GradientTexture2D.new()
		tex2d.gradient = gradient
		tex2d.width = width_val
		tex2d.height = height_val
		tex = tex2d
	else:
		var tex1d := GradientTexture1D.new()
		tex1d.gradient = gradient
		tex1d.width = width_val
		tex = tex1d

	var save_path: String = params.get("save_path", "")
	var save_path_err = McpPathValidator.write_error(save_path, "save_path")
	if save_path_err != null:
		return save_path_err
	if not save_path.is_empty():
		var err := McpResourceIO.guarded_save(tex, save_path, _connection)
		if err != OK:
			return {"error": "Failed to save GradientTexture to %s (code %d)" % [save_path, err]}

	return {
		"status": "ok",
		"type": "GradientTexture2D" if is_2d else "GradientTexture1D",
		"width": width_val,
		"save_path": save_path,
	}


func sample_curve(params: Dictionary) -> Dictionary:
	var curve_path: String = params.get("curve_path", "")
	var curve_path_err = McpPathValidator.read_error(curve_path, "curve_path")
	if curve_path_err != null:
		return curve_path_err
	var offset: float = float(params.get("offset", 0.5))

	if curve_path.is_empty() or not ResourceLoader.exists(curve_path):
		return {"error": "Curve resource not found at: %s" % curve_path}

	var res := load(curve_path)
	if res is Curve:
		return {"status": "ok", "value": res.sample(offset)}
	elif res is Curve2D:
		var p: Vector2 = res.sample_baked(offset * res.get_baked_length())
		return {"status": "ok", "position": [p.x, p.y]}
	elif res is Curve3D:
		var p: Vector3 = res.sample_baked(offset * res.get_baked_length())
		return {"status": "ok", "position": [p.x, p.y, p.z]}

	return {"error": "Resource is not a recognized Curve type."}


func sample_gradient(params: Dictionary) -> Dictionary:
	var gradient_path: String = params.get("gradient_path", "")
	var gradient_path_err = McpPathValidator.resource_error(gradient_path, "gradient_path", "Gradient")
	if gradient_path_err != null:
		return gradient_path_err
	var offset: float = float(params.get("offset", 0.5))

	if gradient_path.is_empty() or not ResourceLoader.exists(gradient_path):
		return {"error": "Gradient resource not found at: %s" % gradient_path}

	var res := load(gradient_path)
	if res is Gradient:
		var col: Color = res.sample(offset)
		return {"status": "ok", "color": [col.r, col.g, col.b, col.a]}

	return {"error": "Resource is not a Gradient."}


## Replace every point of an existing Curve, Curve2D or Curve3D, held by a node
## property (undoable) or stored in a resource file.
## Points: {offset, value, left_tangent?, right_tangent?} for Curve,
## {position, in?, out?, tilt?} for Curve2D/Curve3D.
func set_points(params: Dictionary) -> Dictionary:
	var home_error: Variant = McpResourceIO.validate_home(params)
	if home_error != null:
		return home_error
	var points: Array = params.get("points", [])
	var resource_path: String = params.get("resource_path", "")
	var resource_path_err = McpPathValidator.read_error(resource_path, "resource_path")
	if resource_path_err != null:
		return resource_path_err
	var node: Node = null
	var property: String = params.get("property", "")
	var current: Resource = null
	if resource_path.is_empty():
		var scene_root := _get_scene_root()
		if scene_root == null:
			return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No scene is open")
		node = _find_scene_node(scene_root, params.get("path", ""))
		if node == null:
			return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Node not found: %s" % params.get("path", ""))
		current = node.get(property) as Resource
	elif ResourceLoader.exists(resource_path):
		current = load(resource_path)
	else:
		return ErrorCodes.make(ErrorCodes.RESOURCE_NOT_FOUND, "Curve not found: %s" % resource_path)
	if not (current is Curve or current is Curve2D or current is Curve3D):
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "Target holds no Curve, Curve2D or Curve3D (create one with resource_manage create first)")

	var curve: Resource = current.duplicate()
	curve.call("clear_points")
	for index in points.size():
		var point: Variant = points[index]
		if not point is Dictionary:
			return ErrorCodes.make(ErrorCodes.WRONG_TYPE, "points[%d] must be an object" % index)
		if curve is Curve:
			curve.add_point(
				Vector2(float(point.get("offset", 0.0)), float(point.get("value", 0.0))),
				float(point.get("left_tangent", 0.0)), float(point.get("right_tangent", 0.0))
			)
		elif curve is Curve2D:
			var p2 := _vec3(point.get("position"))
			var in2 := _vec3(point.get("in"))
			var out2 := _vec3(point.get("out"))
			curve.add_point(Vector2(p2.x, p2.y), Vector2(in2.x, in2.y), Vector2(out2.x, out2.y))
		else:
			curve.add_point(_vec3(point.get("position")), _vec3(point.get("in")), _vec3(point.get("out")))
			curve.set_point_tilt(index, float(point.get("tilt", 0.0)))

	var details := {"curve_class": curve.get_class(), "point_count": curve.get("point_count")}
	if node == null:
		details["reason"] = "The resource file was rewritten"
		var saved := McpResourceIO.save_to_disk(curve, resource_path, true, "Curve", details, _connection)
		if saved.has("data"):
			curve.take_over_path(resource_path)
		return saved
	_set_undoable(node, {property: curve}, "Set %s points on %s" % [property, node.name])
	details.merge({"path": _scene_path(node), "property": property, "undoable": true})
	return {"data": details}


static func _vec3(value: Variant) -> Vector3:
	if value is Dictionary:
		return Vector3(float(value.get("x", 0)), float(value.get("y", 0)), float(value.get("z", 0)))
	if value is Array and value.size() >= 2:
		return Vector3(float(value[0]), float(value[1]), float(value[2]) if value.size() > 2 else 0.0)
	return Vector3.ZERO
