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
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")
	func _process(_delta: float) -> void:
		var now: int = Time.get_ticks_usec()
		if last_usec > 0: frames.append([now - last_usec, str(BOOT_LOG._step_name)])
		last_usec = now

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_LOAD_GAME_FRAMES_FAIL ", label)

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
	root.add_child(world)
	var waited: int = 0
	while overlay and not bool(world.get("_boot_loading_finished")) and waited < 20000:
		await process_frame
		waited += 1
	paused = false
	for i: int in 3: await process_frame
	return world

func _run() -> void:
	# 1. A saved character.
	var first: Node = await _boot(false, null)
	check(QA.enter_game(first), "actual Main enters")
	for i: int in 30: await process_frame
	first.save_timer = -100000
	first.gold = 123456
	check(first._save_game(true) == OK, "the character is saved")
	var path: String = first.save_path()
	first.queue_free()
	for i: int in 5: await process_frame
	check(FileAccess.file_exists(path), "the save exists")
	# 2. Synchronous load (Main instantiated directly).
	var direct: Node = await _boot(false, null)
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
	world.queue_free()
	await process_frame
	print("WORLD_LOAD_GAME_FRAMES_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "frames":frames.size(), "slow_frames_ms":slow, "keys":direct_digest.size()}))
	quit(0 if failures.is_empty() else 1)
