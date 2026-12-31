@tool
class_name McpServerVersionCheck
extends RefCounted

## Published v4 compatibility value. Lifecycle owns the authenticated
## handshake and episode transition; this class intentionally owns no timer,
## connection, or manager reference.


## Leading numeric `major.minor.patch` of a version as `[major, minor, patch]`,
## or `[]` when it does not start that way (a dev build, a malformed pin).
## A suffix after the patch (`4.0.3+local.1`, `4.1.0-rc1`) is ignored; a
## dangling separator (`4.0.3+`) is not a version.
static func version_tuple(version: String) -> Array:
	var regex := RegEx.create_from_string("^(\\d+)\\.(\\d+)\\.(\\d+)(?:$|[.+-][0-9A-Za-z][0-9A-Za-z.+-]*$)")
	var found := regex.search(version.strip_edges())
	if found == null:
		return []
	return [int(found.get_string(1)), int(found.get_string(2)), int(found.get_string(3))]


static func compare(a: Array, b: Array) -> int:
	for index in range(3):
		if int(a[index]) != int(b[index]):
			return -1 if int(a[index]) < int(b[index]) else 1
	return 0


static func evaluate(actual_version: String, expected_version: String) -> Dictionary:
	if actual_version.is_empty():
		return {"compatible": false, "reason": "missing_version"}
	if actual_version == expected_version:
		return {"compatible": true, "reason": ""}
	var actual_tuple := version_tuple(actual_version)
	var expected_tuple := version_tuple(expected_version)
	if not actual_tuple.is_empty() and not expected_tuple.is_empty():
		## An older minor lacks tools this plugin ships, so it must be replaced.
		var compatible: bool = (
			int(actual_tuple[0]) == int(expected_tuple[0])
			and int(actual_tuple[1]) >= int(expected_tuple[1])
		)
		return {
			"compatible": compatible,
			"reason": "" if compatible else "version_mismatch",
		}
	return {
		"compatible": false,
		"reason": "version_mismatch",
	}
