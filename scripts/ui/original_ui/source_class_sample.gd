extends Node2D
## A class body standing on an original preview floor (ClassSample_* /
## CardSample of UI/ClassGenderChange and UI/ClassChange): the renderer and the
## bank of the player's own body (original_source_preview.gd), idle, facing the
## viewer. Nothing is drawn while the installed bank cannot show it.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const INSTALL = preload("res://scripts/lineagem_pack_install.gd")
const FACING_SOUTH: int = 2
const STEP_SECONDS: float = 1.0 / 12.0
## A bank that a worker still reads is asked again, for about ten seconds.
const TRIES: int = 300
var _key: String = ""
var _context: Dictionary = {}
var _preview: Node2D
var _tries: int = 0
var _clock: float = 0.0

func setup(key: String, context: Dictionary) -> void:
	_key = key
	_context = context.duplicate(true)

func drawn() -> bool:
	return is_instance_valid(_preview) and _preview.installed()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	if not drawn():
		_tries += 1
		if _tries > TRIES: set_process(false)
		elif _tries > 1: _mount() # the window is on screen first
		return
	_clock += delta
	if _clock < STEP_SECONDS: return
	_preview.advance_source(_clock, "idle", FACING_SOUTH, 0, false)
	_clock = 0.0

func _mount() -> void:
	if is_instance_valid(_preview):
		_preview.clear()
		_preview.free()
	_preview = PREVIEW.new()
	_preview.name = "OriginalBody"
	_preview.cached_frames = true
	_preview.frame_plan_max = 16
	add_child(_preview)
	if _preview.configure(_key, INSTALL.active_manifest(), _context) and _preview.installed():
		_preview.advance_source(0.0, "idle", FACING_SOUTH, 0, false)

func _exit_tree() -> void:
	if is_instance_valid(_preview): _preview.clear()
