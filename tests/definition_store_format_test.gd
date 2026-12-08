extends SceneTree
## Stored definition tables (user://current523_bake) are keyed by
## STORE_FORMAT instead of the reader's whole script, so ordinary edits of
## current523_definition_rows.gd no longer make every phone re-convert every
## table during play. This test keeps that safe: the code between
## [store-format-begin] and [store-format-end] decides what a stored table
## holds; when it changes, STORE_FORMAT must change too.
##   godot --headless --path <repo> --script res://tests/definition_store_format_test.gd
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS_PATH := "res://scripts/resources/current523_definition_rows.gd"
## STORE_FORMAT -> SHA-256 of the format region text. Add a new entry (with a
## new STORE_FORMAT) when the region changes; never edit an existing hash.
const RECORDED: Dictionary = {
	"twilight.current523.definition-store.v7": "2680969b3391f0eb403b9a6021fff74c99f8884d923fc492d0a6dd2846b9f297",
	"twilight.current523.definition-store.v6": "6541bbf5c36c0c0e63280ce16736eb09a84a4b292dc4b005dcc8ed5ba2989f96",
	"twilight.current523.definition-store.v5": "29b4d0884c99f1330fb2eb23cb4dac0129ac2bd543788d61362c9e65d9ebeee6",
	"twilight.current523.definition-store.v4": "257aa48fa0fe2d5f24d41eb9075f1aa42db9b2f489fbac7d1d4dad093ed55e8c",
	"twilight.current523.definition-store.v3": "df41c6d8258a8b81a8d0467beec1d9a32de11d124d517fbd5bb59a8e2cd82b5b",
	"twilight.current523.definition-store.v2": "5f1decea0ed1e696df5694167d08e3ed378e3082ac4f0b0ad9a25e8d9829def4",
	"twilight.current523.definition-store.v1": "c4f51cdc3daab371b5a94987d3227dd15642c3fddd01d665674937b3073b8aa3",
}
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("DEFINITION_STORE_FORMAT_FAIL: " + label)

func _initialize() -> void:
	var text: String = FileAccess.get_file_as_string(ROWS_PATH)
	var begin: int = text.find("## [store-format-begin]")
	var end: int = text.find("## [store-format-end]")
	check(begin > 0 and end > begin, "the store format region is marked")
	var digest: String = text.substr(begin, end - begin).sha256_text() if begin > 0 and end > begin else ""
	check(RECORDED.has(ROWS.STORE_FORMAT), "STORE_FORMAT %s is recorded" % ROWS.STORE_FORMAT)
	check(RECORDED.get(ROWS.STORE_FORMAT, "") == digest, "stored table format code changed (sha %s): give it a new STORE_FORMAT and record it" % digest)
	# Keys exist only for a verified original archive on this device.
	if not ROWS.verified_key().is_empty():
		check(ROWS._bake_key("Bonus") != ROWS._bake_key("SpellClass"), "each table has its own key")
	check(not ROWS.BAKE_CODE.has(ROWS_PATH), "the reader's whole script is not part of the stored table key")
	# The key's code part is fixed, not the bake store's code hash: a store,
	# seed-adoption or logging fix no longer re-converts every table, and the
	# editor and the exported game compute the same key.
	var source: String = FileAccess.get_file_as_string(ROWS_PATH)
	var key_function: String = source.substr(source.find("static func _bake_key("), 400)
	check(key_function.contains("code = STORE_CODE") and not key_function.contains("code_key("), "the stored table key does not hash the bake store's code")
	check(ROWS.COMPATIBLE_STORE_FORMATS[0] == ROWS.COMPATIBLE_V6 and ROWS._legacy_bake_code().length() == 64, "v6 tables written under the old code part are still found")
	check(ROWS._bake_key("Bonus", ROWS.COMPATIBLE_V6, ROWS._legacy_bake_code()) != ROWS._bake_key("Bonus") or ROWS.verified_key().is_empty(), "the legacy key differs from the current one")
	print("DEFINITION_STORE_FORMAT_RESULT " + JSON.stringify({"checks":checks, "failures":failures, "region_sha256":digest}))
	quit(0 if failures.is_empty() else 1)
