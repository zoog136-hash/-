extends RefCounted
## The original UI pack for the original 523 lobby screen
## (original_lobby_skin.gd), or null for the lobby's own screen.
##
## The lobby runs right after the boot loading screen, where opening the
## full original UI bake closed phones (523.1433, source_loading_scope.gd).
## Until the lobby has its own small scoped cache (as the loading screen
## does), the full pack is opened here only on an explicit request:
## `--original-lobby` (tests and device checks) or TWILIGHT_ORIGINAL_LOBBY=1.
## Without it the lobby keeps its own screen.
const SELECTION = preload("res://scripts/ui/original_ui/source_main_selection.gd")
const FLAG := "--original-lobby"
const ENV := "TWILIGHT_ORIGINAL_LOBBY"

static func requested() -> bool:
	return OS.get_cmdline_user_args().has(FLAG) or OS.get_environment(ENV) == "1"

static func open() -> RefCounted:
	if not requested(): return null
	var selected: Dictionary = SELECTION.selected_pack()
	if not selected.get("ok", false) or not selected.get("selected", false): return null
	return selected.get("pack") as RefCounted
