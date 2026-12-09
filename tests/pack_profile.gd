extends RefCounted
## Pack-mode profile files for checks that need a user:// file to be ABSENT.
##
## With `-- --source523-pack=<root>` the Source523Pack autoload
## (scripts/boot/source523_pack.gd) writes its selections into user:// before
## a test script runs: the map selection (current523_aden_play.cfg), the
## actor bank selection (current523_source_bank.json) and others. A check
## that guards "this file must not exist" (it writes and removes its own
## fixture there) would refuse to run. Only when the autoload configured the
## pack in this very launch, the check moves exactly those pack-written files
## aside, runs its unchanged assertions against the absent file, and puts the
## pack's bytes back afterwards (restore() verifies their SHA-256).
##
## Without the pack nothing is moved: a file that exists then is not one this
## launch wrote, and the check's own guard refuses as before.
##
##   const PROFILE = preload("res://tests/pack_profile.gd")
##   var aside: Dictionary = PROFILE.set_aside([OPTIONS.PATH])
##   if FileAccess.file_exists(OPTIONS.PATH): ... existing guard ...
##   ...
##   if PROFILE.moved(aside): check(PROFILE.restore(aside), "pack-written profile files restored")
const SUFFIX := ".pack-mode-aside"
const SOURCE523 = preload("res://scripts/boot/source523_pack.gd")

## Pack-launch fallbacks for checks whose original part waits for a dedicated
## input (an environment variable or user argument). The optional original-pack
## run passes only --source523-pack; when the autoload applied it in this
## launch, the input falls back to what the autoload selected in the same
## launch. Every reader still verifies its own SHA-256 pins. Without the pack
## (or with the dedicated input given) the value is exactly the dedicated one.
##
##   const PACK = preload("res://tests/pack_profile.gd")
##   var source: String = PACK.definitions("TWILIGHT_X_DEFINITIONS")
##   var ui_dir: String = PACK.ui(OS.get_environment("TWILIGHT_SOURCE_UI_PACK"))
##   if PACK.mode("--runtime" in OS.get_cmdline_user_args()): ...

## The selections the autoload applied for this launch's --source523-pack:
## {"environment": {...}, "bank": {...}, ...} (see Source523Pack.selections),
## recomputed from the same descriptor, so a check that changes its own process
## environment still gets the launch's selection. Empty without the pack.
static func selection() -> Dictionary:
	if not pack_configured(): return {}
	var base: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): base = argument.trim_prefix("--source523-pack=")
	var read: Dictionary = SOURCE523.read_descriptor(base.path_join(SOURCE523.DESCRIPTOR_MEMBER))
	if not read.get("ok", false): return {}
	return SOURCE523.selections(base, read.descriptor, SOURCE523.read_addons(base))

## The dedicated definitions archive `name` names, or (empty, pack launch) the
## pinned 523 tables archive the autoload selected (TWILIGHT_PATCH523_CONTENT).
## An empty `name` asks for the pack launch's archive only.
static func definitions(name: String) -> String:
	var value: String = OS.get_environment(name) if not name.is_empty() else ""
	if not value.is_empty(): return value
	return str(selection().get("environment", {}).get("TWILIGHT_PATCH523_CONTENT", ""))

## A dedicated original UI directory `value`, or (empty, pack launch) the
## installed original UI the autoload selected (TWILIGHT_SOURCE_UI).
static func ui(value: String) -> String:
	if not value.is_empty(): return value
	return str(selection().get("environment", {}).get("TWILIGHT_SOURCE_UI", ""))

## The installed original UI's pinned manifest SHA-256 (pack launch), or "".
static func ui_sha256() -> String:
	return str(selection().get("environment", {}).get("TWILIGHT_SOURCE_UI_SHA256", ""))

## A mode whose only reason to be off is "needs the pack": `on` as given, or
## true when the autoload applied --source523-pack in this launch.
static func mode(on: bool) -> bool:
	return on or pack_configured()

## The SP2 bank the autoload selected ({"manifest_path", "manifest_sha256",
## "tables_zip", ...}), or {} without the pack.
static func bank() -> Dictionary:
	return selection().get("bank", {})

## True when the Source523Pack autoload applied --source523-pack in this launch.
static func pack_configured() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return false
	var node: Node = tree.root.get_node_or_null("Source523Pack")
	if node == null or node.get("configured") != true: return false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): return true
	return false

## Moves each existing file in `paths` aside, only in pack mode.
## Returns {"ok":bool, "files":{path:sha256}} ("files" empty without the pack).
static func set_aside(paths: Array) -> Dictionary:
	var result: Dictionary = {"ok":true, "files":{}}
	if not pack_configured(): return result
	for path: String in paths:
		if not FileAccess.file_exists(path): continue
		var sha: String = FileAccess.get_sha256(path)
		if FileAccess.file_exists(path + SUFFIX) or DirAccess.rename_absolute(path, path + SUFFIX) != OK:
			result.ok = false
			push_error("PACK_PROFILE could not move aside " + path)
			continue
		result.files[path] = sha
	return result

static func moved(state: Dictionary) -> bool:
	return not state.get("files", {}).is_empty()

## Puts the pack-written bytes back (the check's own fixture at that path is
## replaced) and returns true only when every restored file has its old SHA-256.
static func restore(state: Dictionary) -> bool:
	var ok: bool = bool(state.get("ok", false))
	for path: String in state.get("files", {}):
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
		if DirAccess.rename_absolute(path + SUFFIX, path) != OK or FileAccess.get_sha256(path) != str(state.files[path]):
			ok = false
			push_error("PACK_PROFILE could not restore " + path)
	state["files"] = {}
	return ok
