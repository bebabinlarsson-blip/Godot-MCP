@tool
class_name McpUpdateManager
extends Node

## Notify only. This fork has no release signing key, so the plugin never
## downloads or installs an update: it says a newer release exists and the dock
## opens that release's page in the browser.

const RELEASES_URL := "https://api.github.com/repos/bebabinlarsson-blip/Godot-MCP/releases/latest"
## The page URL is built from this and a validated tag, never taken from the response.
const RELEASE_PAGE_PREFIX := "https://github.com/bebabinlarsson-blip/Godot-MCP/releases/tag/"
const MAX_RELEASE_METADATA_BYTES := 1024 * 1024
const REQUEST_TIMEOUT_SEC := 10.0
const ClientConfigurator := preload("res://addons/godot_ai/client_configurator.gd")


signal update_check_completed(result: Dictionary)

var _check_request: HTTPRequest


## Asynchronous, so start-up never waits for it.
func check_for_updates() -> void:
	if (
		_check_request != null
		or DisplayServer.get_name() == "headless"
		or ClientConfigurator.is_dev_checkout()
	):
		return
	_check_request = HTTPRequest.new()
	_check_request.timeout = REQUEST_TIMEOUT_SEC
	_check_request.max_redirects = 0
	_check_request.body_size_limit = MAX_RELEASE_METADATA_BYTES
	_check_request.request_completed.connect(_on_check_completed)
	add_child(_check_request)
	var error := _check_request.request(
		RELEASES_URL, PackedStringArray(["Accept: application/vnd.github+json"])
	)
	if error != OK:
		print("MCP | update check skipped (%s)" % error_string(error))


## Empty unless the response is a published release newer than `local_version`.
static func parse_releases_response(
	result: int, response_code: int, body: PackedByteArray, local_version: String
) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return {}
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary or bool(parsed.get("draft", true)) or bool(parsed.get("prerelease", true)):
		return {}
	var tag := str(parsed.get("tag_name", ""))
	var remote := _version_parts(tag.trim_prefix("v"))
	var local := _version_parts(local_version.get_slice("+", 0))
	if not tag.begins_with("v") or remote.is_empty() or local.is_empty() or not remote > local:
		return {}
	var version := tag.trim_prefix("v")
	return {
		"version": version,
		"url": RELEASE_PAGE_PREFIX + tag,
		"label_text": "Version %s is available" % version,
	}


static func _version_parts(version: String) -> Array[int]:
	var expression := RegEx.create_from_string("^(\\d{1,9})\\.(\\d{1,9})\\.(\\d{1,9})$")
	var found := expression.search(version)
	if found == null:
		return []
	return [int(found.get_string(1)), int(found.get_string(2)), int(found.get_string(3))]


func _on_check_completed(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	_check_request.queue_free()
	_check_request = null
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		print("MCP | update check failed (result %d, HTTP %d)" % [result, response_code])
		return
	var release := parse_releases_response(
		result, response_code, body, ClientConfigurator.get_plugin_version()
	)
	if not release.is_empty():
		update_check_completed.emit(release)
