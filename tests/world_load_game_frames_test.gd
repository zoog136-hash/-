extends SceneTree
## 523.1884: loading a saved character under the Loading overlay was one 8.2 s
## frame (boot.load_game 4.4 s: the save import, the saved map entry with
## land.population 1.4 s and boss prewarm 0.5 s, then the rest). Actual Main:
## a character is created and saved, then Main boots again under the real
## boot condition (paused tree, a "twilight_loading" node) and loads it. A
## recorder that runs while paused notes every frame and the boot step last
## started before it. The import and the map entry must each end their own
## frame, and the loaded state, saved again, must be the same as the state a
## synchronous load gives (per-key SHA-256 of the saved file; keys that
## change with elapsed time are listed in VOLATILE and left out).
## With the original pack the character first stands on a Land 4 spot of its
## own, away from the Giran start village its saved `original_position` holds
## (the host spot where play opened). A split load used to let the 523 play
## restore queued by _set_map run before that stale host position was applied,
## so the character came back in the village and the next save kept it. Here
## the spot must survive a split load, a save and a second split load, and
## the play restore must wait for the load (both paths, also without a pack).
const FRESH = preload("res://tests/support/fresh_start.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const QA = preload("res://tests/qa_class_selection.gd")
## Saved keys that change with the time between two loads of the same save
## (blessing and item regeneration, monster respawn clocks, the transaction
## RNG stream the map entry advances, timed content): they differ between a
## synchronous load and a Loading load on the base code too (measured), so
## they are left out of the comparison.
const VOLATILE: Array[String] = ["saved_at", "saved_unix", "save_time", "last_saved", "timestamp",
	"ainhasad_state", "original_monster_world", "patch523_transaction_rng", "source_item_regen_elapsed", "unconfirmed523"]
var checks: int = 0
var failures: Array[String] = []

class Recorder extends Node:
	var frames: Array = []
	var last_usec: int = 0
	## A 523 play restore landing while the split load waits on a frame (the
	## one _set_map queues does so with the pack): it must be held.
	var world: Node
	var probe: Dictionary = {}
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")
	func _process(_delta: float) -> void:
		var now: int = Time.get_ticks_usec()
		if last_usec > 0: frames.append([now - last_usec, str(BOOT_LOG._step_name)])
		last_usec = now
		if probe.is_empty() and is_instance_valid(world) and str(BOOT_LOG._step_name) in ["world_load_game_map", "world_load_game_finish"]:
			var before: Variant = world.get("_play_restore_held_total")
			world._restore_current523_aden_play()
			probe = {"step":str(BOOT_LOG._step_name), "before":before, "after":world.get("_play_restore_held_total"), "pending":world.get("_play_restore_after_load")}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_LOAD_GAME_FRAMES_FAIL ", label)

## The source cell nearest to `source` (rings of whole cells) that the open
## 523 field can stand on, as source components; empty without one.
func _standable(world: Node, source: Array, radius: int) -> Array:
	var pc: Variant = world.get("_current523_aden_play_controller")
	var field: Variant = pc.get("_source_field") if pc != null and bool(pc.get("source_owned")) else null
	if field == null: return []
	for ring: int in radius + 1:
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring: continue
				var at: Array = [float(source[0]) + dx, float(source[1]) + dy]
				var p: Vector2 = field.coordinates.components_to_world(at)
				if p.is_finite() and field.walkable(p) and field.point_clear(p): return field.coordinates.source_components(p)
	return []

func _spot(world: Node) -> Array:
	var pc: Variant = world.get("_current523_aden_play_controller")
	if pc == null or not bool(pc.get("source_owned")): return []
	return pc._source_field.coordinates.source_components(world.player.global_position)

func _saved_cursor(world: Node) -> Variant:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return value.get("character_source_cursor") if value is Dictionary else null

func _initialize() -> void:
	_run.call_deferred()

func _digest(world: Node) -> Dictionary:
	world._save_game(true)
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	var out: Dictionary = {}
	if not value is Dictionary: return out
	for key: String in value:
		if key in VOLATILE: continue
		out[key] = JSON.stringify(value[key], "", true).sha256_text().left(16)
	return out

## Boots Main and returns it once its boot finished; `overlay` boots under
## the paused Loading condition with the frame recorder.
func _boot(overlay: bool, recorder: Recorder) -> Node:
	if overlay:
		root.add_child(recorder)
		await process_frame
		paused = true
	var world: Node = load("res://Main.tscn").instantiate()
	if overlay: recorder.world = world
	root.add_child(world)
	var waited: int = 0
	while overlay and not bool(world.get("_boot_loading_finished")) and waited < 20000:
		await process_frame
		waited += 1
	paused = false
	for i: int in 3: await process_frame
	return world

func _run() -> void:
	# A new character in the Giran start village, not whatever save an
	# earlier check of the lane left (its own spot is chosen on Land 4).
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	# 1. A saved character.
	var first: Node = await _boot(false, null)
	check(QA.enter_game(first), "actual Main enters")
	for i: int in 30: await process_frame
	if preload("res://tests/pack_presence.gd").definitions():
		await QA.wait_for_aden_source(self, first)
		check(first.current523_aden_source_active(), "with the pack the original map opens for the new character")
	var start: String = FRESH.start_problem(first)
	check(start.is_empty(), "the check starts with a new living character in the start village: %s" % start)
	first.save_timer = -100000
	first.gold = 123456
	# A spot of its own on Land 4, outside the Giran village territory
	# (X 33332..33548): the saved original_position stays the village.
	var village: Array = preload("res://scripts/maps/current523_start_village.gd").source_position()
	var own: Array = _standable(first, [float(village[0]) + 120.0, float(village[1])], 40)
	if bool(first.get("current523_aden_play_active")):
		check(not own.is_empty(), "a standable Land 4 spot away from the village (open Land %d)" % int(first._aden_play_controller().current_source_land().get("land_id", -1)))
		if not own.is_empty():
			var pc: Variant = first.get("_current523_aden_play_controller")
			first.player.global_position = pc._source_field.coordinates.components_to_world(own)
	check(first._save_game(true) == OK, "the character is saved")
	if not own.is_empty():
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(first.save_path()))
		check(saved is Dictionary and saved.get("character_source_cursor",{}).get("source_position") == own
			and saved.get("original_position",{}).get("source") != own, "the save holds the own spot and a different host position: %s" % JSON.stringify([own, saved.get("original_position",{}) if saved is Dictionary else {}]))
	var direct_restores: int = 0
	var path: String = first.save_path()
	first.queue_free()
	for i: int in 5: await process_frame
	check(FileAccess.file_exists(path), "the save exists")
	# 2. Synchronous load (Main instantiated directly).
	var direct: Node = await _boot(false, null)
	direct_restores = int(direct.get("_play_restore_held_total")) if direct.get("_play_restore_held_total") != null else -1
	check(direct_restores == 0, "a synchronous load never holds the 523 play restore (it runs after the load): %d" % direct_restores)
	if not own.is_empty(): check(_spot(direct) == own, "a synchronous load returns to the own spot %s: %s" % [str(own), str(_spot(direct))])
	var direct_digest: Dictionary = _digest(direct)
	direct.queue_free()
	for i: int in 5: await process_frame
	# 3. Load under the paused Loading overlay.
	var recorder := Recorder.new()
	var world: Node = await _boot(true, recorder)
	check(bool(world.get("_boot_overlay_active")), "World booted under the paused loading overlay")
	var frames: Array = recorder.frames.duplicate()
	var ended: Dictionary = {}
	var slow: Array = []
	for frame: Array in frames:
		ended[frame[1]] = true
		if int(frame[0]) >= 100000: slow.append([int(frame[0]) / 1000, frame[1]])
	check(ended.has("world_load_game"), "the save import ends its own frame")
	check(ended.has("world_load_game_map"), "the saved map entry ends its own frame")
	var overlay_digest: Dictionary = _digest(world)
	var differing: Array = []
	for key: String in direct_digest:
		if overlay_digest.get(key) != direct_digest[key]: differing.append(key)
	for key: String in overlay_digest:
		if not direct_digest.has(key): differing.append(key)
	check(not direct_digest.is_empty() and differing.is_empty(), "the loaded state saves the same as a synchronous load: " + str(differing))
	check(int(world.gold) == 123456, "the saved gold is loaded")
	var probe: Dictionary = recorder.probe
	check(probe.get("before") != null and probe.get("after") == int(probe.get("before", 0)) + 1 and probe.get("pending") == true,
		"a 523 play restore landing while the split load waits is held until the load ends: %s" % JSON.stringify(probe))
	check(world.get("_play_restore_after_load") == false, "the held restore is queued again when the load ends")
	if not own.is_empty():
		check(_spot(world) == own, "a split load returns to the own spot %s, not the host position: %s" % [str(own), str(_spot(world))])
		check(world._save_game(true) == OK and (_saved_cursor(world) as Dictionary).get("source_position") == own, "the next save keeps the own spot: %s" % JSON.stringify(_saved_cursor(world)))
	world.queue_free()
	for i: int in 5: await process_frame
	if not own.is_empty():
		var again: Node = await _boot(true, Recorder.new())
		check(_spot(again) == own, "a second split load still returns to the own spot: %s" % str(_spot(again)))
		again.queue_free()
		await process_frame
	FRESH.restore(aside)
	print("WORLD_LOAD_GAME_FRAMES_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "frames":frames.size(), "slow_frames_ms":slow, "keys":direct_digest.size()}))
	quit(0 if failures.is_empty() else 1)
