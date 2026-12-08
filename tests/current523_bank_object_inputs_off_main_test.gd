extends "res://tests/sp2_background_load_test.gd"
## Map objects on Android: a new object's SP2 inputs are prepared off the
## main thread even though the worker role builds stay off there.
##
## Phone (build 91a5df6, aden_world): one frame 880 ms = map.object_refresh
## 863 > map.object_sprite_load 846 > sp2.bank_load 842 > sp2.parse 561 +
## sp2.compact 219: the object that came into view had its members read,
## SHA-256 checked, parsed and packed synchronously, because
## sp2_background_loader.enabled is false on Android.
##
## Checked here with LOADER.enabled = false (the Android setting):
## - the in-play refresh that first meets the object reads/hashes/parses no
##   member on the main thread; the object stays hidden (no holder, no wrong
##   pixels) until its prepared inputs arrive, and is then exactly the
##   synchronous load (same frames, layers, pixels);
## - no worker role build (request_call) is started, and callers gated on
##   LOADER.enabled (field population, boss prewarm) keep the synchronous path;
## - a member whose bytes no longer match its SHA-256 is still rejected, with
##   the synchronous path's message;
## - the 8 s fallback does not parse on the main thread while the loader is
##   full (many object banks asked at once at map entry);
## - inputs_enabled = false restores the previous synchronous behaviour.
## Main-thread time of the first in-play refresh: synchronous (before) vs
## background (after), synthetic members (no private 523 pack here).
##   godot --headless --path <repo> --script res://tests/current523_bank_object_inputs_off_main_test.gd
const OBJECTS = preload("res://scripts/maps/current523_bank_objects.gd")

class Mapping extends RefCounted:
	func to_world(raw: Vector2, _wrap: bool) -> Vector2: return raw

## Counts main-thread member reads (each is a full read + SHA-256, and for a
## member not yet parsed the parse + pack that follows it).
class CountingBank extends "res://scripts/resources/reference_sp2_bank.gd":
	var reads: int = 0
	var loads: int = 0
	func load_bank(manifest_path: String, expected_sha: String, source_actor_id: int, bindings: Dictionary, loop_policy: Dictionary, consumer_scope: String = "", role_actor_ids: Dictionary = {}) -> Dictionary:
		loads += 1
		return super.load_bank(manifest_path, expected_sha, source_actor_id, bindings, loop_policy, consumer_scope, role_actor_ids)
	func _read_verified(file_path: String, spec: Dictionary, supplied_sha: bool, received: bool, member: String) -> PackedByteArray:
		reads += 1
		return super._read_verified(file_path, spec, supplied_sha, received, member)

class Held extends LOADER.Job:
	var release: bool = false
	func run() -> void:
		while not release: OS.delay_msec(2)
		result = {"value": {}}

func _android() -> void:
	_reset()
	LOADER.enabled = false
	LOADER.inputs_enabled = true

func _objects(data: Dictionary, budget: int) -> Node2D:
	var objects: Node2D = OBJECTS.new()
	objects.manifest_path = data.path
	objects.manifest_sha256 = data.sha
	objects.coordinates = Mapping.new()
	objects.sprite_load_budget_usec = budget
	objects._bank = CountingBank.new()
	root.add_child(objects)
	objects.set_process(false)
	return objects

func _rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index: int in range(3): rows.append({"sprite_id": ACTOR, "raw_x": float(index * 32), "raw_y": 0.0})
	return rows

func _no_role_jobs() -> bool:
	for key: String in LOADER._inflight:
		if key.begins_with("role|") or (LOADER._inflight[key] as LOADER.Job).kind == "call": return false
	for key: String in LOADER._ready:
		if key.begins_with("role|") or (LOADER._ready[key] as LOADER.Job).kind == "call": return false
	return true

func _shown(objects: Node2D) -> Array:
	var out: Array = []
	for node: Node2D in objects._nodes:
		var layers: Array = []
		for child: Node in node.get_children():
			var picture: Sprite2D = child as Sprite2D
			layers.append([picture.position, picture.texture.get_image().get_data() if picture.texture != null else PackedByteArray()])
		out.append([node.position, int(node.get_meta("sprite_id")), layers])
	return out

func run() -> void:
	scratch = "user://bank_object_inputs_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var data: Dictionary = big_fixture(scratch.path_join("big"), 40, 120)

	# Before: the Android path as it was (inputs_enabled off = synchronous).
	PARSE_CACHE.reset_for_test(scratch.path_join("cache_before"))
	_android()
	LOADER.inputs_enabled = false
	var before: Node2D = _objects(data, OBJECTS.FRAME_SPRITE_LOAD_BUDGET_USEC)
	var started: int = Time.get_ticks_usec()
	before.refresh(_rows())
	var before_usec: int = Time.get_ticks_usec() - started
	var oracle: Dictionary = before._sprites.get(ACTOR, {})
	check(oracle.get("ok", false) and before._nodes.size() == 3, "synchronous oracle draws the object")
	check(int(before._bank.reads) > 0 and LOADER.requested == 0, "inputs_enabled off: the first refresh reads and parses on the main thread, as before (%d reads)" % int(before._bank.reads))
	var oracle_shown: Array = _shown(before)

	# After: Android setting (enabled false), inputs prepared by workers.
	PARSE_CACHE.reset_for_test(scratch.path_join("cache_after"))
	_android()
	var after: Node2D = _objects(data, OBJECTS.FRAME_SPRITE_LOAD_BUDGET_USEC)
	started = Time.get_ticks_usec()
	after.refresh(_rows())
	var first_usec: int = Time.get_ticks_usec() - started
	check(int(after._bank.reads) == 0, "the in-play refresh reads/parses no member on the main thread (%d reads)" % int(after._bank.reads))
	check(not after._sprites.has(ACTOR) and after._nodes.is_empty() and after._pending_refresh, "the object stays hidden (no holder) until its inputs are ready")
	check(int(after.metrics().get("deferred_records", 0)) == 3 and int(after.metrics().unresolved_records) == 0, "its records are deferred, not unresolved")
	check(LOADER.requested > 0 and LOADER.busy(), "its member/JSON inputs were queued on workers")
	check(_no_role_jobs(), "no worker role build while LOADER.enabled is off")
	check(not BANK.background_loading, "map objects restore the bank default")
	var worst: int = first_usec
	var refreshes: int = 1
	var frames: int = 0
	while after._pending_refresh and frames < 1200:
		frames += 1
		await process_frame
		var shown_before: int = after._nodes.size()
		started = Time.get_ticks_usec()
		after._process_step(0.016)
		var spent: int = Time.get_ticks_usec() - started
		if spent > 200 or after._nodes.size() != shown_before:
			refreshes += 1
			worst = maxi(worst, spent)
		check(after._nodes.is_empty() or after._nodes.size() == 3, "the object appears whole, never partly")
	check(not after._pending_refresh and after._nodes.size() == 3, "the object appears once its inputs are ready (%d frames)" % frames)
	check(int(after._bank.reads) == 0, "no main-thread member read at any point (%d)" % int(after._bank.reads))
	check(bytes_equal(after._sprites.get(ACTOR, {}), oracle), "the prepared sprite equals the synchronous load")
	check(_shown(after) == oracle_shown, "the drawn layers and pixels equal the synchronous load")
	check(_no_role_jobs(), "still no worker role build")
	check(worst < before_usec, "worst in-play refresh is shorter than the synchronous one (%d < %d us)" % [worst, before_usec])
	measured["map_object_first_view"] = {"sync_refresh_usec": before_usec, "background_first_refresh_usec": first_usec, "background_worst_refresh_usec": worst, "frames_until_shown": frames}
	before.free()
	after.free()

	# Callers gated on LOADER.enabled keep the synchronous path on Android.
	_android()
	var request_call_refused: bool = not LOADER.request_call("role|probe", func() -> Dictionary: return {})
	check(request_call_refused and LOADER.idle(), "request_call (worker role build) is refused while LOADER.enabled is off")
	BANK.background_loading = LOADER.enabled
	var population_like: Dictionary = shared(BANK.new(), data)
	BANK.background_loading = false
	check(population_like.get("ok", false) and LOADER.requested == 0, "a population-style shared load stays synchronous (no worker input)")

	# Integrity: a member whose bytes changed (same size) is rejected the same way.
	var tampered: Dictionary = big_fixture(scratch.path_join("tampered"), 40, 120)
	var member_path: String = tampered.path.get_base_dir().path_join("raw/Sprite/%d-0.sp2" % ACTOR)
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(member_path)
	raw[raw.size() - 1] = raw[raw.size() - 1] ^ 0x5a
	write_bytes(member_path, raw)
	_android()
	LOADER.inputs_enabled = false
	var sync_rejection: Dictionary = CountingBank.new().load_bank(tampered.path, tampered.sha, ACTOR, {"idle":3}, {"idle":true}, OBJECTS.SCOPE)
	_android()
	var guarded: Node2D = _objects(tampered, OBJECTS.FRAME_SPRITE_LOAD_BUDGET_USEC)
	guarded.refresh(_rows())
	frames = 0
	while guarded._pending_refresh and frames < 1200:
		frames += 1
		await process_frame
		guarded._process_step(0.016)
	var guarded_sprite: Dictionary = guarded._sprites.get(ACTOR, {})
	check(str(sync_rejection.get("error", "")).begins_with("Original SP2 SHA256 mismatch"), "synchronous load rejects the changed member (%s)" % str(sync_rejection.get("error", "")))
	check(not guarded_sprite.get("ok", true) and guarded._nodes.is_empty(), "the prepared path rejects it too and draws nothing")
	var sync_error: String = str(sync_rejection.get("error", ""))
	check(str(guarded.metrics().unresolved_source_ids.get(str(ACTOR), "")) == sync_error or str(guarded_sprite.get("error", "")).begins_with("Original SP2 SHA256 mismatch"), "with the synchronous path's message (%s)" % str(guarded_sprite.get("error", "")))
	guarded.free()

	# A full loader past the fallback deadline: still deferred, no main parse.
	PARSE_CACHE.reset_for_test(scratch.path_join("cache_full"))
	_android()
	var held: Array = []
	for index: int in range(LOADER.MAX_INFLIGHT):
		var job := Held.new()
		job.kind = "json"
		job.key = "held|%d" % index
		check(LOADER._dispatch(job), "an unrelated input occupies loader slot %d" % index)
		held.append(job)
	var full: Node2D = _objects(data, OBJECTS.FRAME_SPRITE_LOAD_BUDGET_USEC)
	var deadline_key: String = var_to_str([data.path, data.sha, ACTOR, "idle", 3, ACTOR, OBJECTS.SCOPE])
	BANK._background_since[deadline_key] = Time.get_ticks_msec() - BANK.BACKGROUND_WAIT_MAX_MSEC - 1
	full.refresh(_rows())
	check(int(full._bank.reads) == 0 and full._nodes.is_empty() and full._pending_refresh, "past the deadline with a full loader the object still waits off the main thread")
	# Other callers' results keep arriving (serial changes) while every slot
	# stays taken: an attempt could only defer again, so the bank is not
	# re-validated for each of them (phone boss run: 3,053 such attempts).
	var loads_waiting: int = int(full._bank.loads)
	for tick: int in range(60):
		LOADER.serial += 1
		full._process_step(0.016)
	check(int(full._bank.loads) == loads_waiting and full._pending_refresh and full._nodes.is_empty(), "with no free loader slot, unrelated results start no new load attempt (%d -> %d)" % [loads_waiting, int(full._bank.loads)])
	for job: Held in held: job.release = true
	frames = 0
	while full._pending_refresh and frames < 1200:
		frames += 1
		await process_frame
		full._process_step(0.016)
	check(full._nodes.size() == 3 and int(full._bank.reads) == 0 and bytes_equal(full._sprites.get(ACTOR, {}), oracle), "it then appears from prepared inputs, equal to the synchronous load")
	check(int(full._bank.loads) - loads_waiting <= 4, "once slots free, it loads in a few attempts (%d)" % (int(full._bank.loads) - loads_waiting))
	check(full._sprite_waits.is_empty(), "a loaded sprite keeps no input wait")
	full.free()

	_reset()
	PARSE_CACHE.enabled = true
	print("MAP_OBJECT_INPUTS_OFF_MAIN_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "synthetic_only": true, "measured": measured}))
	quit(0 if failures.is_empty() else 1)
