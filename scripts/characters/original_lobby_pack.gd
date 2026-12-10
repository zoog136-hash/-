extends RefCounted
## The original UI pack for the original 523 lobby screen
## (original_lobby_skin.gd), or null for the lobby's own screen.
##
## The lobby never opens the full original UI bake (523.1433: opening it right
## after the boot loading screen closed phones). It opens only the lobby's
## small scoped cache (source_lobby_scope.gd), which the world writes after
## the HUD verified the full pack and the startup seed carries. A missing,
## stale or damaged scope gives null: the lobby keeps its own screen.
const SCOPE = preload("res://scripts/ui/original_ui/source_lobby_scope.gd")

## The selected original UI pack root and pin (no file is read).
static func selection() -> Dictionary:
	var root: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var sha: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source-ui="): root = argument.trim_prefix("--source-ui=")
		elif argument.begins_with("--source-ui-sha256="): sha = argument.trim_prefix("--source-ui-sha256=")
	return {"root": root, "sha": sha}

static var last_status: Dictionary = {}

static func open() -> RefCounted:
	var selected: Dictionary = selection()
	if str(selected.root).is_empty() or str(selected.sha).length() != 64:
		last_status = {"ok": false, "reason": "not_selected"}
		return null
	last_status = SCOPE.open(str(selected.root), str(selected.sha))
	var pack: Variant = last_status.get("pack")
	last_status.erase("pack")
	preload("res://scripts/boot/boot_progress_log.gd").mark("original_lobby_scope", last_status)
	return pack as RefCounted
