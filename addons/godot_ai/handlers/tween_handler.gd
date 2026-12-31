@tool
extends "res://addons/godot_ai/handlers/command_handler.gd"

const NodeHandler := preload("res://addons/godot_ai/handlers/node_handler.gd")
const ErrorCodes := preload("res://addons/godot_ai/utils/error_codes.gd")

## Handles Godot Tween creation, procedural motion presets (juice/game feel),
## and procedural tween code generation.

## The parameters each preset reads; passing another preset's one is an error.
const PRESET_PARAMS := {
	"punch_scale": ["punch_factor"],
	"shake_2d": ["amplitude"],
	"float_bob": ["bob_distance", "loops"],
	"fade": ["target_alpha"],
	"flash_color": ["flash_color"],
	"progress_fill": ["target_value"],
	"bounce_in": ["drop_offset"],
	"spin": ["revolutions"],
}

var _undo_redo: EditorUndoRedoManager
var _connection: McpConnection


func _init(undo_redo: EditorUndoRedoManager, connection: McpConnection = null) -> void:
	_undo_redo = undo_redo
	_connection = connection


func _parse_trans_type(trans_str: String) -> Tween.TransitionType:
	match trans_str.to_lower():
		"sine": return Tween.TRANS_SINE
		"quint": return Tween.TRANS_QUINT
		"quart": return Tween.TRANS_QUART
		"quad": return Tween.TRANS_QUAD
		"expo": return Tween.TRANS_EXPO
		"elastic": return Tween.TRANS_ELASTIC
		"cubic": return Tween.TRANS_CUBIC
		"circ": return Tween.TRANS_CIRC
		"bounce": return Tween.TRANS_BOUNCE
		"back": return Tween.TRANS_BACK
		"spring": return Tween.TRANS_SPRING
		_: return Tween.TRANS_LINEAR


func _parse_ease_type(ease_str: String) -> Tween.EaseType:
	match ease_str.to_lower():
		"in": return Tween.EASE_IN
		"out": return Tween.EASE_OUT
		"in_out": return Tween.EASE_IN_OUT
		"out_in": return Tween.EASE_OUT_IN
		_: return Tween.EASE_IN_OUT


func create_tween(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene to create tween in")

	var node_path: String = params.get("node_path", "")
	if node_path.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "node_path must be specified")

	var target_node := _find_scene_node(scene_root, node_path)
	if target_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Target node not found at %s" % node_path)

	var prop: String = params.get("property", "")
	if prop.is_empty():
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "property must be specified")

	var current_val = target_node.get_indexed(NodePath(prop))
	if current_val == null:
		return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "%s has no property '%s'" % [target_node.get_class(), prop])
	var raw_target = params.get("target_value")
	var final_val = NodeHandler._coerce_value(raw_target, typeof(current_val))
	if typeof(final_val) != typeof(current_val):
		return ErrorCodes.make(ErrorCodes.WRONG_TYPE,
			"target_value for '%s' must be %s; got %s" % [prop, type_string(typeof(current_val)), JSON.stringify(raw_target)])
	var duration: float = float(params.get("duration", 0.5))
	var trans_str: String = params.get("trans_type", "linear")
	var ease_str: String = params.get("ease_type", "in_out")
	var delay: float = float(params.get("delay", 0.0))
	var relative: bool = bool(params.get("relative", false))

	var trans := _parse_trans_type(trans_str)
	var ease_mode := _parse_ease_type(ease_str)

	var tween := target_node.create_tween()
	tween.set_trans(trans).set_ease(ease_mode)

	var prop_tweener = tween.tween_property(target_node, NodePath(prop), final_val, duration)
	if delay > 0.0:
		prop_tweener.set_delay(delay)
	if relative:
		prop_tweener.as_relative()
	var end_val = current_val + final_val if relative else final_val
	_record_tween(scene_root, target_node, tween, {prop: [current_val, end_val]})

	return {
		"data": {
			"node_path": _scene_path(target_node),
			"property": prop,
			"initial_value": current_val,
			"target_value": final_val,
			"duration": duration,
			"trans_type": trans_str,
			"ease_type": ease_str,
			"delay": delay,
			"relative": relative,
			"tween_started": true,
			"undoable": true,
		}
	}


## The tween animates the edited node, so record where it started and where it
## ends without applying either now. Undo and redo both stop the tween first.
func _record_tween(scene_root: Node, node: Node, tween: Tween, values: Dictionary) -> void:
	var undo := EditorInterface.get_editor_undo_redo()
	undo.create_action("MCP: Tween %s" % node.name, UndoRedo.MERGE_DISABLE, scene_root)
	undo.add_do_method(tween, "kill")
	undo.add_undo_method(tween, "kill")
	for prop: String in values:
		undo.add_do_method(node, "set_indexed", NodePath(prop), values[prop][1])
		undo.add_undo_method(node, "set_indexed", NodePath(prop), values[prop][0])
	undo.commit_action(false)


func preset_animation(params: Dictionary) -> Dictionary:
	var scene_root := _get_scene_root()
	if scene_root == null:
		return ErrorCodes.make(ErrorCodes.EDITOR_NOT_READY, "No active scene to execute preset animation in")

	var node_path: String = params.get("node_path", "")
	var target_node := _find_scene_node(scene_root, node_path)
	if target_node == null:
		return ErrorCodes.make(ErrorCodes.NODE_NOT_FOUND, "Target node not found at %s" % node_path)

	var preset: String = params.get("preset", "punch_scale").to_lower()
	var duration: float = float(params.get("duration", 0.3))

	if PRESET_PARAMS.has(preset):
		for names: Array in PRESET_PARAMS.values():
			for name: String in names:
				if params.has(name) and not name in PRESET_PARAMS[preset]:
					return ErrorCodes.make(
						ErrorCodes.INVALID_PARAMS,
						"Preset '%s' does not use '%s'. It takes: %s" % [preset, name, ", ".join(PRESET_PARAMS[preset])]
					)

	## Read before the preset runs: some presets move the node first.
	var before: Dictionary = {}
	for prop in ["scale", "position", "rotation", "modulate", "value"]:
		before[prop] = target_node.get(prop)

	var tween := target_node.create_tween()
	var details: Dictionary = {}
	## Property -> where the preset leaves it.
	var ends: Dictionary = {}

	match preset:
		"punch_scale":
			var punch_factor: float = float(params.get("punch_factor", 1.25))
			var orig_scale: Vector2 = target_node.get("scale") if target_node.get("scale") != null else Vector2.ONE
			var peaked_scale := orig_scale * punch_factor
			tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(target_node, "scale", peaked_scale, duration * 0.4)
			tween.tween_property(target_node, "scale", orig_scale, duration * 0.6)
			details = {"preset": "punch_scale", "punch_factor": punch_factor, "orig_scale": [orig_scale.x, orig_scale.y]}
			ends = {"scale": before["scale"]}

		"shake_2d":
			var amplitude: float = float(params.get("amplitude", 8.0))
			var orig_pos: Vector2 = target_node.get("position") if target_node.get("position") != null else Vector2.ZERO
			var step_time := duration / 6.0
			tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(target_node, "position", orig_pos + Vector2(amplitude, -amplitude * 0.5), step_time)
			tween.tween_property(target_node, "position", orig_pos + Vector2(-amplitude * 0.8, amplitude * 0.6), step_time)
			tween.tween_property(target_node, "position", orig_pos + Vector2(amplitude * 0.5, -amplitude * 0.3), step_time)
			tween.tween_property(target_node, "position", orig_pos + Vector2(-amplitude * 0.3, amplitude * 0.2), step_time)
			tween.tween_property(target_node, "position", orig_pos, step_time * 2.0)
			details = {"preset": "shake_2d", "amplitude": amplitude, "orig_position": [orig_pos.x, orig_pos.y]}
			ends = {"position": before["position"]}

		"float_bob":
			var bob_distance: float = float(params.get("bob_distance", 10.0))
			var loops: int = int(params.get("loops", 0))
			var orig_pos: Vector2 = target_node.get("position") if target_node.get("position") != null else Vector2.ZERO
			tween.set_loops(loops)
			tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(target_node, "position:y", orig_pos.y - bob_distance, duration * 0.5)
			tween.tween_property(target_node, "position:y", orig_pos.y, duration * 0.5)
			details = {"preset": "float_bob", "bob_distance": bob_distance, "loops": loops}
			ends = {"position": before["position"]}

		"fade":
			var target_alpha: float = float(params.get("target_alpha", 0.0))
			tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(target_node, "modulate:a", target_alpha, duration)
			details = {"preset": "fade", "target_alpha": target_alpha}
			if before["modulate"] != null:
				var faded: Color = before["modulate"]
				faded.a = target_alpha
				ends = {"modulate": faded}

		"flash_color":
			var orig_mod: Color = target_node.get("modulate") if target_node.get("modulate") != null else Color.WHITE
			var flash_col: Color = Color.WHITE
			var parsed_col: Variant = McpJsonValues.parse_color(params.get("flash_color", flash_col))
			if parsed_col == null:
				tween.kill()
				return ErrorCodes.make(ErrorCodes.WRONG_TYPE,
					"flash_color must be a color name, '#rrggbb', [r, g, b, a] or {r, g, b, a}")
			flash_col = parsed_col
			tween.tween_property(target_node, "modulate", flash_col, duration * 0.2)
			tween.tween_property(target_node, "modulate", orig_mod, duration * 0.8)
			details = {"preset": "flash_color", "orig_modulate": [orig_mod.r, orig_mod.g, orig_mod.b, orig_mod.a]}
			ends = {"modulate": before["modulate"]}

		"progress_fill":
			var target_val: float = float(params.get("target_value", 100.0))
			tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(target_node, "value", target_val, duration)
			details = {"preset": "progress_fill", "target_value": target_val}
			ends = {"value": target_val}

		"bounce_in":
			var drop_offset: float = float(params.get("drop_offset", 100.0))
			var orig_pos: Vector2 = target_node.get("position") if target_node.get("position") != null else Vector2.ZERO
			target_node.set("position", orig_pos + Vector2(0, -drop_offset))
			tween.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tween.tween_property(target_node, "position", orig_pos, duration)
			details = {"preset": "bounce_in", "drop_offset": drop_offset}
			ends = {"position": before["position"]}

		"spin":
			var revolutions: float = float(params.get("revolutions", 1.0))
			var orig_rot: float = float(target_node.get("rotation")) if target_node.get("rotation") != null else 0.0
			tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(target_node, "rotation", orig_rot + revolutions * TAU, duration)
			details = {"preset": "spin", "revolutions": revolutions}
			ends = {"rotation": orig_rot + revolutions * TAU}

		_:
			tween.kill()
			return ErrorCodes.make(ErrorCodes.INVALID_PARAMS, "Unknown preset: %s" % preset)

	var values: Dictionary = {}
	for prop: String in ends:
		if before[prop] != null:
			values[prop] = [before[prop], ends[prop]]
	if not values.is_empty():
		_record_tween(scene_root, target_node, tween, values)

	var data := {
		"node_path": _scene_path(target_node),
		"preset": preset,
		"duration": duration,
		"details": details,
		"tween_started": true,
		"undoable": not values.is_empty(),
	}
	if values.is_empty():
		data["reason"] = "The node has none of the properties this preset animates"
	return {"data": data}


func generate_code(params: Dictionary) -> Dictionary:
	var target_var: String = params.get("target_var", "self")
	var property: String = params.get("property", "position")
	var target_value_str: String = str(params.get("target_value", "Vector2(100, 100)"))
	var duration: float = float(params.get("duration", 0.5))
	var trans_type: String = params.get("trans_type", "linear").to_upper()
	var ease_type: String = params.get("ease_type", "in_out").to_upper()
	var delay: float = float(params.get("delay", 0.0))
	var is_relative: bool = bool(params.get("relative", false))

	var code := ""
	code += "var tween := create_tween()\n"
	code += "tween.set_trans(Tween.TRANS_%s).set_ease(Tween.EASE_%s)\n" % [trans_type, ease_type]
	var call_line := "var tweener = tween.tween_property(%s, \"%s\", %s, %.2f)" % [target_var, property, target_value_str, duration]
	if delay > 0.0:
		call_line += ".set_delay(%.2f)" % delay
	if is_relative:
		call_line += ".as_relative()"
	code += call_line + "\n"

	return {
		"data": {
			"code": code,
			"property": property,
			"duration": duration,
		}
	}
