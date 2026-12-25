extends Node2D
## The disguise while 카므플라주 lasts (camouflage523.gd): the chosen monster's own
## body, made from the inputs its actor was admitted with, moved by the
## player's motion. Without that body (no pack, a page not there) the player
## keeps the own look. It lives as long as the buff it was made for; death,
## another map, another class and every way the buff ends take it off.
const BODY = preload("res://scripts/monsters/current523_source_bank_view.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
const TRIES: int = 20
const RETRY_SECONDS: float = 0.1
var body: BODY = null
var shown_name: String = ""
## Why there is no body, for tests and records.
var body_status: String = ""
var _service: WeakRef
var _buff_name: String = ""
var _skill_id: String = ""
var _after: Dictionary = {}
var _map: String = ""
var _job: String = ""
var _inputs: Array = []
var _tries: int = TRIES
var _wait: float = 0.0
var _over: bool = false

func begin(service: Object, skill: Dictionary, after: Dictionary, target: TwilightMonster) -> void:
	_service = weakref(service)
	_buff_name = str(skill.name); _skill_id = str(skill.id); _after = after
	_map = str(service.world.active_map_id); _job = str(service.world.job_class)
	shown_name = target.monster_name
	_inputs = target.source_view_inputs().duplicate()

func _ready() -> void:
	(get_parent() as TwilightPlayer).disguise = self
	_make_body()

func running() -> bool:
	return not _over and int(_service.get_ref().world.active_skill_buffs.get(_buff_name, {}).get("disguise523", 0)) == get_instance_id()

func _make_body() -> void:
	if _inputs.size() != 2: _tries = 0; body_status = "no_original_body"; return
	_tries -= 1
	_wait = RETRY_SECONDS
	var made := BODY.new()
	if not made.configure_admitted(_inputs[0], _inputs[1]):
		body_status = str(made.selection_status.get("reason", made.selection_status.get("status", "")))
		if body_status != BODY.PREVIEW.REFERENCE_BANK.ROLE_DEFERRED: _tries = 0
		made.free()
		return
	_tries = 0
	body_status = ""
	made.follow_field_motion(_service.get_ref().world.field_map)
	add_child(made)
	body = made
	_shown()

func _process(delta: float) -> void:
	var service: Object = _service.get_ref()
	if service == null: return
	var world: Node = service.world
	if not running() or world.hp <= 0 or str(world.active_map_id) != _map or str(world.job_class) != _job:
		_end(service, world)
		return
	if body == null:
		if _tries > 0:
			_wait -= delta
			if _wait <= 0.0: _make_body()
		return
	var player: TwilightPlayer = world.player
	var state: String = player.motion.state
	if state in ["walk", "run"]:
		# The walk loop covers one cell, in the time the player takes for it.
		var loop: float = body.duration(state) if body.duration(state) > 0.0 else body.duration("walk")
		if loop > 0.0: delta *= loop * WALK.cells_per_second() * player.walk_speed_multiplier()
	body.advance(delta, state, player.motion.facing8, player.motion.sequence, player.motion.active, false)
	if not body.visible: # a frame it could not draw: the own look, no gap
		body.queue_free()
		body = null
		body_status = "frame_unavailable"
		_shown()

func _shown() -> void:
	var player: TwilightPlayer = get_parent()
	player._refresh_visual_visibility()
	var world: Node = _service.get_ref().world
	world.refresh_player_name_card()
	world._layout_player_overhead()

func drop() -> void:
	if _over: return
	_over = true
	set_process(false)
	hide()
	if is_instance_valid(body): body.queue_free()
	body = null
	var player: Node = get_parent()
	if player is TwilightPlayer:
		if player.disguise == self: player.disguise = null
		_shown()
	queue_free()

func _end(service: Object, world: Node) -> void:
	var worn: bool = running()
	drop()
	if worn:
		service.dispel_active_buff(_buff_name)
		service._buffs_changed()
	if world.hp <= 0 or str(world.job_class) != _job: return
	# FinalSpell. Its own ID: the smoke of the buff's end looks at the skill's.
	if not _after.is_empty():
		service.apply_buff({"id":"approx523:" + _skill_id, "name":_buff_name + " (발동)", "duration":float(_after.duration), "stats":service.child_buff_stats(_after), "buff_flags":_after.get("buff_flags", {}), "mode":"approx_proc"})
	world._publish_timed_buff_hud()
