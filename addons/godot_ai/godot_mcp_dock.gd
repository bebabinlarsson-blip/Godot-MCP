@tool
class_name GodotMcpDock
extends VBoxContainer

## The Godot MCP dock: one status line that names the next step, and four tabs
## (Connect, Log, Tools, Settings).
##
## This is a replaceable view. plugin.gd owns the server, the client workers and
## the settings; the dock emits intents and paints the snapshots it is given, so
## detaching it never destroys running work.

signal client_action_requested(client_id: String, action: String)
signal client_status_refresh_requested(client_ids: Array[String], force: bool)
signal lifecycle_action_requested(action: int)
signal mcp_logging_changed(enabled: bool)
signal plugin_reload_requested(reason: String)
signal settings_apply_requested(changes: Dictionary, reload: bool)
signal endpoint_retry_requested

enum LifecycleAction { RECOVER_INCOMPATIBLE = 0, RESTART_SERVER = 1 }

const Client := preload("res://addons/godot_ai/clients/_base.gd")
const ClientConfigurator := preload("res://addons/godot_ai/client_configurator.gd")
const EventBus := preload("res://addons/godot_ai/utils/mcp_event_bus.gd")
const McpAllowHosts := preload("res://addons/godot_ai/utils/allow_hosts.gd")
const ServerState := preload("res://addons/godot_ai/utils/mcp_server_state.gd")
const Settings := preload("res://addons/godot_ai/utils/settings.gd")
const ToolCatalog := preload("res://addons/godot_ai/tool_catalog.gd")

const RELEASES_PAGE := "https://github.com/bebabinlarsson-blip/Godot-MCP/releases"
const UV_INSTALL_DOCS_URL := "https://docs.astral.sh/uv/getting-started/installation/"
const MAX_ACTIVITY_ROWS := 200
const MAX_DETAIL_CHARS := 600
const EXAMPLE_PROMPT := "What is in the scene I have open in Godot?"

## Set by plugin.gd before the dock enters the tree.
var vision_routing = null

var _connected := false
var _transport: Dictionary = {}
var _server: Dictionary = {}
var _uv_recheck_pending := false

var _status_icon: TextureRect
var _status_label: Label
var _status_detail: Label
var _fix_btn: Button
var _fix_action := Callable()
var _recover_confirm: ConfirmationDialog

var _update_banner: PanelContainer
var _update_label: Label
var _update_status_label: Label
var _update_btn: Button
var _release_url := ""
var _endpoint_retry_pending := false

var _tabs: TabContainer
var _client_hint: Label
var _found_list: VBoxContainer
var _other_fold: FoldableContainer
var _other_list: VBoxContainer
## client id -> {box, button, state, detail, manual, manual_text, status, installed}
var _client_rows: Dictionary = {}
var _client_results_seen := false
var _busy_clients: Array = []

var _activity: Tree
var _activity_label: Label
var _errors_only: CheckBox
var _call_count := 0
var _error_count := 0

var _tool_checks: Dictionary = {}
var _tools_label: Label
var _tools_apply: Button

var _http_spin: SpinBox
var _ws_spin: SpinBox
var _settings_box: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(_px(310), _px(300))
	_build_ui()


func _enter_tree() -> void:
	EventBus.subscribe(_on_tool_call)


func _exit_tree() -> void:
	EventBus.unsubscribe(_on_tool_call)


func _ready() -> void:
	if vision_routing != null:
		var fold := _fold("Screenshots for AI without vision")
		_settings_box.add_child(fold)
		_settings_box.move_child(fold, _settings_box.get_child_count() - 3)
		var box := VBoxContainer.new()
		fold.add_child(box)
		vision_routing.build_section(box)
	for entry in EventBus.get_history():
		_on_tool_call(entry)
	_request_client_status_refresh(false)
	_open_once.call_deferred()


## The dock starts behind the Inspector tabs, where nobody finds it. Bring it to
## the front the first time it appears in a project, then leave the layout alone.
func _open_once() -> void:
	var settings := EditorInterface.get_editor_settings()
	if settings.get_project_metadata("godot_ai", "dock_shown", false) or not is_inside_tree():
		return
	settings.set_project_metadata("godot_ai", "dock_shown", true)
	if get_parent().has_method("make_visible"):
		get_parent().call("make_visible")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_request_client_status_refresh(false)
		if _uv_recheck_pending:
			_uv_recheck_pending = false
			plugin_reload_requested.emit("uv_installed")


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	add_theme_constant_override("separation", _px(6))
	_build_header()
	_build_update_banner()
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)
	_build_connect_tab(_tab("Connect"))
	_build_activity_tab(_tab("Log"))
	_build_tools_tab(_tab("Tools"))
	_build_settings_tab(_tab("Settings"))
	_paint_status()


func _build_header() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(6))
	_status_icon = TextureRect.new()
	_status_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(_status_icon)
	_status_label = _label("")
	_status_label.add_theme_font_override("font", _editor_font("bold"))
	row.add_child(_status_label)
	add_child(row)
	_status_detail = _label("", true)
	add_child(_status_detail)
	_fix_btn = _button("", func() -> void: _fix_action.call())
	add_child(_fix_btn)

	_recover_confirm = ConfirmationDialog.new()
	_recover_confirm.title = "Replace the other server?"
	_recover_confirm.dialog_text = (
		"This stops the other Godot MCP server and starts the one that belongs to this project."
		+ "\nAn AI app that is using the other server loses its connection."
	)
	_recover_confirm.ok_button_text = "Replace"
	_recover_confirm.confirmed.connect(
		func() -> void: lifecycle_action_requested.emit(LifecycleAction.RECOVER_INCOMPATIBLE)
	)
	add_child(_recover_confirm)


func _build_update_banner() -> void:
	_update_banner = PanelContainer.new()
	_update_banner.visible = false
	var box := VBoxContainer.new()
	_update_banner.add_child(box)
	_update_status_label = _label("")
	_update_status_label.visible = false
	box.add_child(_update_status_label)
	_update_label = _label("", true)
	box.add_child(_update_label)
	_update_btn = _button("Open release page", _on_update_pressed)
	box.add_child(_update_btn)
	add_child(_update_banner)


func _build_connect_tab(box: VBoxContainer) -> void:
	_client_hint = _label("Looking for AI apps on this computer…", true)
	box.add_child(_client_hint)
	_found_list = VBoxContainer.new()
	box.add_child(_found_list)
	_other_fold = _fold("Other apps")
	_other_list = VBoxContainer.new()
	_other_fold.add_child(_other_list)
	box.add_child(_other_fold)
	for id in ClientConfigurator.client_ids():
		_build_client_row(id)
	var refresh := _button("Look again", func() -> void: _request_client_status_refresh(true))
	refresh.tooltip_text = "Check again which AI apps are installed and connected."
	box.add_child(refresh)


func _build_client_row(id: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(2))
	var line := HBoxContainer.new()
	box.add_child(line)
	var name_label := _label(ClientConfigurator.client_display_name(id))
	line.add_child(name_label)
	var state := Label.new()
	state.add_theme_color_override("font_color", _color("success_color"))
	line.add_child(state)
	var button := Button.new()
	button.text = "Connect"
	button.pressed.connect(_on_client_pressed.bind(id))
	line.add_child(button)
	var detail := _label("", true)
	detail.visible = false
	box.add_child(detail)
	var manual := VBoxContainer.new()
	manual.visible = false
	manual.add_child(_label("Do it by hand instead:", true))
	var manual_text := TextEdit.new()
	manual_text.editable = false
	manual_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	manual_text.custom_minimum_size.y = _px(90)
	manual.add_child(manual_text)
	manual.add_child(_button("Copy", func() -> void: DisplayServer.clipboard_set(manual_text.text)))
	box.add_child(manual)
	_other_list.add_child(box)
	_client_rows[id] = {
		"box": box, "button": button, "state": state, "detail": detail,
		"manual": manual, "manual_text": manual_text,
		"status": Client.Status.NOT_CONFIGURED, "installed": false,
	}


func _build_activity_tab(box: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	_activity_label = _label("")
	box.add_child(_activity_label)
	_errors_only = CheckBox.new()
	_errors_only.text = "Errors only"
	_errors_only.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_errors_only.toggled.connect(func(_on: bool) -> void: _filter_activity())
	bar.add_child(_errors_only)
	var clear := Button.new()
	clear.text = "Clear"
	clear.pressed.connect(_on_activity_cleared)
	bar.add_child(clear)
	box.add_child(bar)
	_activity = Tree.new()
	_activity.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_activity.custom_minimum_size.y = _px(180)
	_activity.hide_root = true
	_activity.columns = 2
	_activity.set_column_expand(1, false)
	_activity.set_column_custom_minimum_width(1, _px(70))
	_activity.create_item()
	box.add_child(_activity)
	_paint_activity_label()


func _build_tools_tab(box: VBoxContainer) -> void:
	box.add_child(_label(
		"Switch off groups you do not need. Fewer tools means less for the AI to read, and some AI apps only accept a limited number.",
		true,
	))
	_tools_label = _label("")
	box.add_child(_tools_label)
	var excluded := ClientConfigurator.excluded_domains().split(",", false)
	for domain in ToolCatalog.DOMAINS:
		var check := CheckBox.new()
		check.text = str(domain.label)
		check.tooltip_text = "%s\n\nTools: %s" % [domain.about, ", ".join(domain.tools)]
		check.button_pressed = not excluded.has(str(domain.id))
		check.toggled.connect(func(_on: bool) -> void: _paint_tools())
		box.add_child(check)
		_tool_checks[str(domain.id)] = check
	_tools_apply = _button("Apply and reload the plugin", func() -> void:
		settings_apply_requested.emit({"excluded_domains": _excluded_from_checks()}, true)
	)
	## Under the count, so it stays in view while the list scrolls.
	box.add_child(_tools_apply)
	box.move_child(_tools_apply, 2)
	_paint_tools()


func _build_settings_tab(box: VBoxContainer) -> void:
	_settings_box = box
	var auto := CheckBox.new()
	auto.text = "Connect AI apps automatically"
	auto.tooltip_text = "Adds this server to the settings of every AI app found on this computer when the project opens."
	auto.button_pressed = Settings.auto_configure_clients_enabled()
	auto.toggled.connect(func(on: bool) -> void:
		EditorInterface.get_editor_settings().set_setting(Settings.SETTING_AUTO_CONFIGURE_CLIENTS, on)
	)
	box.add_child(auto)
	var logging := CheckBox.new()
	logging.text = "Print tool calls in the Output panel"
	logging.button_pressed = Settings.mcp_logging_enabled()
	logging.toggled.connect(func(on: bool) -> void:
		Settings.set_mcp_logging_enabled(on)
		mcp_logging_changed.emit(on)
	)
	box.add_child(logging)

	var ports := _fold("Ports")
	var ports_box := VBoxContainer.new()
	ports.add_child(ports_box)
	ports_box.add_child(_label("Change these only when another program uses the same port. Press Update on your AI app afterwards.", true))
	_http_spin = _port_row(ports_box, "AI apps (HTTP)", ClientConfigurator.http_port())
	_ws_spin = _port_row(ports_box, "Editor (WebSocket)", ClientConfigurator.ws_port())
	ports_box.add_child(_button("Apply and reload the plugin", func() -> void:
		_apply_ports(int(_http_spin.value), int(_ws_spin.value))
	))
	box.add_child(ports)

	var lan := _fold("Allow other computers")
	var lan_box := VBoxContainer.new()
	lan.add_child(lan_box)
	lan_box.add_child(_label(
		"Off when empty, which is the safe choice. Addresses listed here can reach this server over your network, and the server can change files in this project.",
		true,
	))
	var hosts := LineEdit.new()
	hosts.placeholder_text = "for example 192.168.1.20"
	hosts.text = ClientConfigurator.allow_hosts()
	lan_box.add_child(hosts)
	var hosts_error := _label("", true)
	hosts_error.visible = false
	lan_box.add_child(hosts_error)
	lan_box.add_child(_button("Apply and reload the plugin", func() -> void:
		var bad := McpAllowHosts.invalid_tokens(McpAllowHosts.normalize(hosts.text))
		hosts_error.visible = not bad.is_empty()
		hosts_error.text = "Not a valid address: %s" % ", ".join(bad)
		if bad.is_empty():
			settings_apply_requested.emit({"allow_hosts": hosts.text}, true)
	))
	box.add_child(lan)

	var row := HFlowContainer.new()
	var restart := Button.new()
	restart.text = "Restart server"
	restart.pressed.connect(
		func() -> void: lifecycle_action_requested.emit(LifecycleAction.RESTART_SERVER)
	)
	row.add_child(restart)
	var reload := Button.new()
	reload.text = "Reload plugin"
	reload.pressed.connect(func() -> void: plugin_reload_requested.emit("dock"))
	row.add_child(reload)
	box.add_child(row)

	var link := LinkButton.new()
	var plugin_config := ConfigFile.new()
	plugin_config.load("res://addons/godot_ai/plugin.cfg")
	link.text = "Version %s. See if there is a newer one" % plugin_config.get_value("plugin", "version", "unknown")
	link.uri = RELEASES_PAGE
	box.add_child(link)


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, _px(6))
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(6))
	margin.add_child(box)
	return box


func _fold(title: String) -> FoldableContainer:
	var fold := FoldableContainer.new()
	fold.title = title
	fold.title_text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fold.folded = true
	return fold


func _label(text: String, muted := false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if muted:
		label.add_theme_color_override("font_color", _color("font_readonly_color"))
	return label


func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(pressed)
	return button


func _port_row(parent: VBoxContainer, text: String, value: int) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_child(_label(text))
	var spin := SpinBox.new()
	spin.min_value = ClientConfigurator.MIN_PORT
	spin.max_value = ClientConfigurator.MAX_PORT
	spin.value = value
	row.add_child(spin)
	parent.add_child(row)
	return spin


static func _px(size: float) -> float:
	return size * EditorInterface.get_editor_scale()


static func _color(color_name: String) -> Color:
	return EditorInterface.get_editor_theme().get_color(color_name, "Editor")


static func _editor_font(font_name: String) -> Font:
	return EditorInterface.get_editor_theme().get_font(font_name, "EditorFonts")


static func _editor_icon(icon_name: String) -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon(icon_name, "EditorIcons")


# ---------------------------------------------------------------------------
# Status line
# ---------------------------------------------------------------------------

func present_transport_snapshot(snapshot: Dictionary) -> void:
	var was_connected := _connected
	_connected = bool(snapshot.get("connected", false))
	var status: Variant = snapshot.get("status", {})
	_transport = status.duplicate(true) if status is Dictionary else {}
	_paint_status()
	if _connected and not was_connected:
		_request_client_status_refresh(false)


func present_lifecycle_snapshot(snapshot: Dictionary) -> void:
	_server = snapshot.duplicate(true)
	_paint_status()


func present_lifecycle_action_result(accepted: bool) -> void:
	_paint_status()
	if not accepted:
		_status_detail.text = "That did not work. Try Reload plugin in the Settings tab."
		_status_detail.visible = true


func _paint_status() -> void:
	var view := _status_view()
	_status_icon.texture = _editor_icon(str(view.icon))
	_status_label.text = str(view.text)
	_status_detail.text = str(view.get("detail", ""))
	_status_detail.visible = not _status_detail.text.is_empty()
	_fix_action = view.get("action", Callable())
	_fix_btn.text = str(view.get("button", ""))
	_fix_btn.visible = _fix_action.is_valid()


## What the header says: icon, one sentence, and at most one next step.
func _status_view() -> Dictionary:
	if _connected:
		return {"icon": "StatusSuccess", "text": "Ready for your AI app"}
	var state := int(_server.get("state", ServerState.UNINITIALIZED))
	var message := str(_server.get("message", ""))
	match state:
		ServerState.NO_COMMAND:
			return {
				"icon": "StatusError",
				"text": "One thing is missing: uv",
				"detail": "Godot MCP uses the free tool uv to run its server. Install it, then come back to this window.",
				"button": "How to install uv",
				"action": _on_install_uv,
			}
		ServerState.PORT_EXCLUDED, ServerState.FOREIGN_PORT:
			return {
				"icon": "StatusError",
				"text": "Another program uses the same port",
				"detail": message,
				"button": "Use free ports",
				"action": _on_use_free_ports,
			}
		ServerState.INCOMPATIBLE:
			var can_replace := bool(_server.get("can_recover_incompatible", false))
			return {
				"icon": "StatusError",
				"text": "A different Godot MCP version is already running",
				"detail": message,
				"button": "Replace it" if can_replace else "Use free ports",
				"action": _recover_confirm.popup_centered if can_replace else _on_use_free_ports,
			}
		ServerState.CRASHED:
			return {
				"icon": "StatusError",
				"text": "The server stopped",
				"detail": message if not message.is_empty() else "The Output panel at the bottom shows why.",
				"button": "Try again",
				"action": func() -> void: plugin_reload_requested.emit("retry_after_crash"),
			}
		ServerState.STOPPED, ServerState.STOPPING:
			return {
				"icon": "StatusWarning",
				"text": "The server is off",
				"button": "Start",
				"action": func() -> void: plugin_reload_requested.emit("start_server"),
			}
	if str(_server.get("episode_state", "")) == "BLOCKED" and not message.is_empty():
		return {
			"icon": "StatusError",
			"text": "The server cannot start",
			"detail": message,
			"button": "Try again",
			"action": func() -> void: plugin_reload_requested.emit("retry_blocked"),
		}
	if str(_transport.get("phase", "")) == "blocked":
		return {
			"icon": "StatusError",
			"text": "The editor cannot reach the server",
			"detail": str(_transport.get("reason", "")),
			"button": "Try again",
			"action": func() -> void: plugin_reload_requested.emit("retry_transport"),
		}
	return {
		"icon": "StatusWarning",
		"text": "Starting…",
		"detail": "The first start downloads the server and can take a minute.",
	}


func _on_install_uv() -> void:
	## The next window focus after this reloads the plugin, which looks for uv again.
	ClientConfigurator.invalidate_uv_detection()
	_uv_recheck_pending = true
	OS.shell_open(UV_INSTALL_DOCS_URL)


func _on_use_free_ports() -> void:
	## Both ports move together: one server holds both of them.
	var http := ClientConfigurator.suggest_free_port(ClientConfigurator.http_port() + 1)
	var ws := ClientConfigurator.suggest_free_port(ClientConfigurator.ws_port() + 1)
	if ws == http:
		ws = ClientConfigurator.suggest_free_port(ws + 1)
	_apply_ports(http, ws)


func _apply_ports(http: int, ws: int) -> void:
	settings_apply_requested.emit({"http_port": http, "ws_port": ws}, true)


# ---------------------------------------------------------------------------
# Update banner
# ---------------------------------------------------------------------------

func present_update_check(result: Dictionary) -> void:
	_release_url = str(result.get("url", ""))
	_update_label.text = str(result.get("label_text", ""))
	_update_banner.visible = true


## Applies only the keys that are present: progress arrives as partial states.
func present_update_state(state: Dictionary) -> void:
	if state.has("endpoint_retry"):
		_endpoint_retry_pending = bool(state.endpoint_retry)
		if not _endpoint_retry_pending:
			_update_btn.text = "Open release page"
	if state.has("button_text"):
		_update_btn.text = str(state.button_text)
	if state.has("button_disabled"):
		_update_btn.disabled = bool(state.button_disabled)
	if state.has("status_text"):
		_update_status_label.text = str(state.status_text)
		_update_status_label.visible = not _update_status_label.text.is_empty()
	if state.has("label_text"):
		_update_label.text = str(state.label_text)
	if state.has("banner_visible"):
		_update_banner.visible = bool(state.banner_visible)


func _on_update_pressed() -> void:
	if _endpoint_retry_pending:
		endpoint_retry_requested.emit()
	elif not _release_url.is_empty():
		OS.shell_open(_release_url)


## Godot can leave its shared progress dialog under one of our modal windows.
## Return it before removing the dock: freeing it leaves the editor's pointer dangling.
func release_editor_progress_dialog() -> void:
	if not is_inside_tree():
		return
	for dialog in find_children("*", "ProgressDialog", true, false):
		dialog.reparent(get_tree().root)


# ---------------------------------------------------------------------------
# Connect tab
# ---------------------------------------------------------------------------

func _request_client_status_refresh(force: bool) -> void:
	var ids: Array[String] = []
	ids.assign(ClientConfigurator.client_ids())
	client_status_refresh_requested.emit(ids, force)


func present_client_status_refresh_results(results: Dictionary) -> void:
	_client_results_seen = true
	for id in results:
		## A running Connect or Remove owns its row until it reports back.
		if not _client_rows.has(id) or _busy_clients.has(id):
			continue
		var result: Dictionary = results[id]
		_client_rows[id].installed = bool(result.get("installed", false))
		_paint_client(id, int(result.get("status", Client.Status.NOT_CONFIGURED)), str(result.get("error_msg", "")))
	_arrange_clients()


func present_client_work_snapshot(snapshot: Dictionary) -> void:
	_busy_clients = snapshot.get("busy_actions", [])
	var names: Dictionary = snapshot.get("action_names", {})
	## False while an update replaces the scripts a worker would be running.
	var accepting := bool(snapshot.get("accepting_work", true))
	for id in _client_rows:
		var button: Button = _client_rows[id].button
		button.disabled = _busy_clients.has(id) or not accepting
		if _busy_clients.has(id):
			button.text = "Removing…" if str(names.get(id, "")) == "remove" else "Connecting…"
		else:
			button.text = _client_button_text(_client_rows[id].status)


func present_client_action_result(id: String, action: String, result: Dictionary, _prewarm: Variant = {}) -> void:
	if not _client_rows.has(id):
		return
	var row: Dictionary = _client_rows[id]
	_busy_clients.erase(id)
	row.button.disabled = false
	if str(result.get("status", "")) == "ok":
		row.manual.visible = false
		if action == "remove":
			_paint_client(id, Client.Status.NOT_CONFIGURED, "")
		else:
			_paint_client(id, Client.Status.CONFIGURED, ClientConfigurator.configure_sweep_note(id))
	else:
		_paint_client(id, Client.Status.ERROR, str(result.get("message", "It did not work.")))
		if action == "configure":
			row.manual_text.text = ClientConfigurator.manual_command(id)
			row.manual.visible = not row.manual_text.text.is_empty()
	_paint_client_hint()


func present_client_action_timeout(id: String, _action: String, detail: String) -> void:
	if _client_rows.has(id):
		_busy_clients.erase(id)
		_client_rows[id].button.disabled = false
		_paint_client(id, Client.Status.ERROR, detail)


func _on_client_pressed(id: String) -> void:
	var connected: bool = _client_rows[id].status == Client.Status.CONFIGURED
	client_action_requested.emit(id, "remove" if connected else "configure")


func _paint_client(id: String, status: int, note: String) -> void:
	var row: Dictionary = _client_rows[id]
	row.status = status
	row.state.text = "Connected" if status == Client.Status.CONFIGURED else ""
	row.button.text = _client_button_text(status)
	row.button.flat = status == Client.Status.CONFIGURED
	if status == Client.Status.CONFIGURED_MISMATCH and note.is_empty():
		note = "Set up for another version or port. Press Update."
	row.detail.text = note
	row.detail.visible = not note.is_empty()
	row.detail.add_theme_color_override(
		"font_color", _color("error_color" if status == Client.Status.ERROR else "font_readonly_color")
	)


static func _client_button_text(status: int) -> String:
	match status:
		Client.Status.CONFIGURED:
			return "Remove"
		Client.Status.CONFIGURED_MISMATCH:
			return "Update"
		Client.Status.ERROR:
			return "Try again"
	return "Connect"


## Installed or already connected apps on top, everything else folded away.
func _arrange_clients() -> void:
	var others := 0
	for id in _client_rows:
		var row: Dictionary = _client_rows[id]
		var found: bool = row.installed or row.status in [
			Client.Status.CONFIGURED, Client.Status.CONFIGURED_MISMATCH
		]
		others += 0 if found else 1
		var target := _found_list if found else _other_list
		if row.box.get_parent() != target:
			row.box.reparent(target, false)
		target.move_child(row.box, -1)
	_other_fold.title = "Other apps (%d)" % others
	_other_fold.visible = others > 0
	_paint_client_hint()


func _paint_client_hint() -> void:
	if not _client_results_seen:
		return
	var connected: Array[String] = []
	for id in _client_rows:
		if _client_rows[id].status == Client.Status.CONFIGURED:
			connected.append(ClientConfigurator.client_display_name(id))
	if not connected.is_empty():
		_client_hint.text = "Restart your AI app once, then ask it: “%s”" % EXAMPLE_PROMPT
	elif _found_list.get_child_count() > 0:
		_client_hint.text = "Press Connect next to the AI app you use."
	else:
		_client_hint.text = "No AI app was found on this computer. Install one, or pick yours under Other apps."
		_other_fold.folded = false


# ---------------------------------------------------------------------------
# Log tab
# ---------------------------------------------------------------------------

func _on_tool_call(entry: Dictionary) -> void:
	var ok := bool(entry.get("ok", true))
	_call_count += 1
	_error_count += 0 if ok else 1
	var root := _activity.get_root()
	var item := _activity.create_item(root, 0)
	item.set_metadata(0, ok)
	item.set_icon(0, _editor_icon("StatusSuccess" if ok else "StatusError"))
	item.set_text(0, str(entry.get("tool", "")))
	item.set_text(1, "%d ms" % roundi(float(entry.get("duration_ms", 0.0))))
	item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	var tip := "%s\n%s" % [
		entry.get("timestamp", ""),
		JSON.stringify(entry.get("params", {})).left(MAX_DETAIL_CHARS),
	]
	if not ok:
		var error: Variant = entry.get("result", {}).get("error", "")
		var text := str(error.get("message", error)) if error is Dictionary else str(error)
		var line := _activity.create_item(item)
		line.set_text(0, text.left(MAX_DETAIL_CHARS))
		line.set_autowrap_mode(0, TextServer.AUTOWRAP_WORD_SMART)
		line.set_custom_color(0, _color("error_color"))
		line.set_selectable(1, false)
	item.set_tooltip_text(0, tip)
	item.visible = not (ok and _errors_only.button_pressed)
	if root.get_child_count() > MAX_ACTIVITY_ROWS:
		root.get_child(-1).free()
	_paint_activity_label()


func _filter_activity() -> void:
	for item in _activity.get_root().get_children():
		item.visible = not (item.get_metadata(0) and _errors_only.button_pressed)


func _on_activity_cleared() -> void:
	EventBus.clear_history()
	_activity.clear()
	_activity.create_item()
	_call_count = 0
	_error_count = 0
	_paint_activity_label()


func _paint_activity_label() -> void:
	if _call_count == 0:
		_activity_label.text = "Nothing yet"
	else:
		_activity_label.text = "%d calls, %d failed" % [_call_count, _error_count]


# ---------------------------------------------------------------------------
# Tools tab
# ---------------------------------------------------------------------------

func _excluded_from_checks() -> String:
	var excluded := PackedStringArray()
	for id in _tool_checks:
		if not _tool_checks[id].button_pressed:
			excluded.append(id)
	return ToolCatalog.canonical(excluded)


func _paint_tools() -> void:
	var excluded := _excluded_from_checks()
	_tools_label.text = "%d of %d tools on" % [
		ToolCatalog.enabled_tool_count(excluded.split(",", false)), ToolCatalog.total_tool_count()
	]
	_tools_apply.visible = excluded != ToolCatalog.canonical(
		ClientConfigurator.excluded_domains().split(",", false)
	)
