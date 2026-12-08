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
