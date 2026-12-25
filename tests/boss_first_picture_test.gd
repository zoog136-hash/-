extends "res://tests/reference_sp2_load_memo_test.gd"
## A boss's original pictures are parsed on worker tasks before they are drawn
## (boss_pictures_ahead.gd). Synthetic SP2 bank only, never the original pack.
##  - a prepared bank whose parses the store let go: the first picture waits for
##    the workers and is then drawn without a parse on the main thread;
##  - the same body, pixels and place as without it;
##  - the waiting spawn leaves the world's random numbers where they were;
##  - its next actions are parsed while the boss stands, and let go once shown;
##  - what is parsed ahead stays inside its limit, and a wait ends.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const AHEAD = preload("res://scripts/monsters/boss_pictures_ahead.gd")
const POPULATION = preload("res://scripts/maps/current523_source_population.gd")
const PREPARED = preload("res://scripts/resources/reference_sp2_prepared_bank.gd")
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const COMPOSITES = preload("res://scripts/resources/actor_frame_composite_cache.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

class World extends Node:
	var rng := RandomNumberGenerator.new()
	var monsters_root := Node2D.new()
	func _init() -> void: add_child(monsters_root)

class Population extends POPULATION:
	var selected: Dictionary = {}
	var attempts: int = 0
	var points: Array[float] = []
	var view: PREVIEW = null
	var active: bool = true
	func _zone_active(_region: Dictionary) -> bool: return active
	func _spawn_slot_measured(slot: Dictionary) -> void:
		attempts += 1
		points.append(world.rng.randf())
		var body := PREVIEW.new()
		body.cached_frames = true
		if not body._configure_selected_roles(selected.duplicate(true), "idle"): return
		if VIEW.first_picture_ahead and VIEW.first_picture_waits(body):
			body.free()
			slot.patch523_spawn_hold = "current523_view_deferred"
			return
		view = body
		add_child(view)
		view.advance_reference_source(0.0, "idle", 5)
		slot.remaining = 0.0

func _selected(data: Dictionary) -> Dictionary:
	return {"ok":true,"consumer":"npc","sprite_id":ACTOR,"manifest_path":data.path,"manifest_sha256":data.sha,
		"role_actions":{"idle":3,"walk":0},"loop_policy":{"idle":true,"walk":true},"host_policy":"boss_first_picture_test"}

func _main_parses() -> int:
	return int(HITCH._details.get("sp2.parse", [0, 0])[1])

## The parses the store let go for want of room; the prepared bank stays.
func _let_go() -> void:
	ASSETS.invalidate_all()
	COMPOSITES.reset_for_tests()

func _pixels(node: Node) -> Array:
	var out: Array = []
	for sprite: Sprite2D in node.find_children("*", "Sprite2D", true, false):
		if sprite.visible and sprite.texture != null: out.append([sprite.position, sprite.texture.get_image().get_data()])
	return out

func _population(data: Dictionary) -> Population:
	var made := Population.new()
	made.world = World.new()
	made.world.rng.seed = 11
	made.selected = _selected(data)
	made.records["boss"] = {"source_m_current523_final": true}
	made.field = PlayableField.new()
	made.field.data = {"map_id": "boss_first_picture"}
	root.add_child(made)
	made.set_process(false)
	return made

func _appear(made: Population, mode: String) -> int:
	var slot: Dictionary = {"region": {"monster_types": ["boss"], "mode": mode}, "slot_id": 0, "monster": null, "remaining": 0.0}
	await process_frame
	_let_go()
	var parses: int = _main_parses()
	made._fill_remaining = POPULATION.FILL_SECONDS
	made._spawn_slot(slot)
	for _frame: int in 600:
		if made.view != null: break
		await process_frame
		if made._retry.is_empty(): made._queue_retry(slot)
		made._drain_retry()
	check(not slot.has("first_picture"), mode + ": the held files are let go with the spawn")
	return _main_parses() - parses

## While it waits there is no boss: nothing to see, nothing that could strike, and
## its field timer state as it was. It waits once: when the wait ends without the
## files it stands at the next attempt. Leaving the map drops the wait.
func _waits_once(data: Dictionary) -> void:
	for leaves: bool in [false, true]:
		var made := _population(data)
		var slot: Dictionary = {"region": {"monster_types": ["boss"], "mode": "boss"}, "slot_id": 0, "monster": null, "remaining": 0.0}
		await process_frame
		_let_go()
		LOADER.clear()
		var timers: String = var_to_str(made.boss_director.states)
		made._fill_remaining = POPULATION.FILL_SECONDS
		made._spawn_slot(slot)
		check(slot.has("first_picture") and slot.monster == null and made.view == null and made.world.monsters_root.get_child_count() == 0, "no boss is there while it waits")
		check(var_to_str(made.boss_director.states) == timers and not slot.has("patch523_spawn_hold") and is_finite(float(slot.remaining)), "and its place and timer are kept")
		if leaves:
			made.configure(made.world, null)
			check(made.slots.is_empty() and made._retry.is_empty(), "leaving the map ends the wait")
		else:
			# The files never came.
			LOADER.clear()
			_let_go()
			slot.first_picture._until = 1
			var parses: int = _main_parses()
			await process_frame
			made._spawn_slot(slot)
			check(made.view != null and made.attempts == 2 and not slot.has("first_picture"), "a wait that is over is not started again: %d attempts" % made.attempts)
			check(_main_parses() > parses, "the missing files are parsed as before")
		slot.clear()
		made.field = null
		made.world.free()
		made.world = null
		made.free()

## The player walks out of the boss's area while its files are read: the slot is
## no longer retried, and must not keep them (25 MB for a large boss).
func _left_meanwhile(data: Dictionary) -> void:
	var left := _population(data)
	var slot: Dictionary = {"region": {"monster_types": ["boss"], "mode": "boss"}, "slot_id": 0, "monster": null, "remaining": 0.0}
	await process_frame
	_let_go()
	LOADER.clear()
	left._fill_remaining = POPULATION.FILL_SECONDS
	left._spawn_slot(slot)
	check(slot.has("first_picture"), "the files are awaited")
	left.active = false
	for _frame: int in 600:
		if left._retry.is_empty(): break
		await process_frame
		left._drain_retry()
	check(left._retry.is_empty() and left.view == null and not slot.has("first_picture"), "a boss area left meanwhile lets its files go")
	left.field = null
	left.world.free()
	left.world = null
	left.free()

func run() -> void:
	scratch = "user://boss_first_picture_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	COMPOSITOR.screen_copy_available = false
	LOADER.enabled = false # The phone: input tasks only.
	HITCH.enabled = true
	var data: Dictionary = fixture(scratch.path_join("bank"))
	ASSETS.reset_for_tests()
	BANK.forget_verified_members()
	var warm := PREVIEW.new()
	warm.cached_frames = true
	check(warm._configure_selected_roles(_selected(data), "idle"), "the body is prepared, as under the loading screen")
	warm.free()
	# 1. An ordinary monster keeps its path: its picture is parsed when drawn.
	var before := _population(data)
	var parsed_before: int = await _appear(before, "normal")
	check(before.attempts == 1 and parsed_before > 0, "without it the first picture parses on the main thread (%d)" % parsed_before)
	# 2. The boss waits for the workers instead.
	var after := _population(data)
	var parsed_after: int = await _appear(after, "boss")
	check(after.view != null and after.attempts == 2, "the boss waits once and then stands: %d attempts" % after.attempts)
	check(parsed_after == 0, "no original file is parsed on the main thread in its first picture (%d)" % parsed_after)
	check(after.view != null and not _pixels(after.view).is_empty() and _pixels(after.view) == _pixels(before.view), "the same pixels at the same place")
	check(after.points.size() == 2 and after.points[0] == after.points[1] and after.points[0] == before.points[0], "the waiting attempt gives its random numbers back: %s" % [after.points])
	check(after.world.rng.state == before.world.rng.state, "the numbers drawn after it are the same")
	await _waits_once(data)
	await _left_meanwhile(data)
	# 3. Its next actions are parsed while it stands.
	var bank: BANK = after.view._reference_bank
	bank._release_parsed()
	_let_go()
	var view := VIEW.new()
	view._preview = after.view
	view._tracks = after.view._playback_tracks
	view._role = "idle"
	view._roles_wanted = true
	for _frame: int in 300:
		view._process(0.0)
		await process_frame
	var parses: int = _main_parses()
	check(view._roles_pictures != null and view._roles_pictures.bytes > 0, "the next actions are held before they are shown")
	check(after.view.advance_reference_source(0.0, "walk", 5) and _main_parses() == parses, "the first step parses nothing on the main thread")
	view._role = "attack"
	for _frame: int in 8: view._process(0.0)
	check(view._roles_pictures != null, "they stay while the attack plays")
	view._role = "idle"
	for _frame: int in 8: view._process(0.0)
	check(view._roles_pictures == null and not view._roles_wanted, "then they are let go")
	view._preview = null
	view.free()
	# 4. The limit and the end of a wait.
	bank._release_parsed()
	_let_go()
	var members: Array[String] = AHEAD.members_of(after.view._playback_tracks.idle, 5, false)
	check(members.size() > 1, "the idle draws several files: %s" % [members])
	var one := AHEAD.new(bank, members, 1)
	for _frame: int in 300:
		if one.step(): break
		await process_frame
	check(one._held.size() == 1, "a full limit asks for no further file: %d" % one._held.size())
	one = null
	bank._release_parsed()
	_let_go()
	var late := AHEAD.new(bank, members)
	late._until = Time.get_ticks_msec()
	check(late.step(), "a wait that takes too long ends")
	late = null
	LOADER.clear()
	for made: Population in [before, after]:
		made.field = null
		made.world.free()
		made.world = null
		made.free()
	print("BOSS_FIRST_PICTURE_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "main_parses_before": parsed_before, "main_parses_after": parsed_after, "synthetic_only": true}))
	quit(0 if failures.is_empty() else 1)
