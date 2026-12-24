extends SceneTree
## AUTO's far search over original ground (Aden): the chunks it is about to
## enter are read on a worker, the routes are the ones the field finds by
## itself, and no read is left on the main thread. Run with --source523-pack.
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
const PACK = preload("res://scripts/maps/current523_source_pack.gd")
const FAR = preload("res://scripts/auto_hunting/far_search.gd")
const PAIRS: int = 12
var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)
		printerr("AUTO_FAR_GROUND_FAIL ", what)

func _initialize() -> void: run.call_deferred()

func open(catalog: Object, pin: String) -> Object:
	var field = FIELD.new()
	check(field.configure_verified_catalog(catalog, pin, 4), "Aden opens")
	return field

func run() -> void:
	var pack: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): pack = value.trim_prefix("--source523-pack=")
	if pack.is_empty():
		print("AUTO_FAR_GROUND_RESULT ", JSON.stringify({"skipped":true, "skip_reason":"needs --source523-pack", "checks":0, "failures":[]}))
		quit(0)
		return
	var catalog = PACK.new()
	var root_path: String = pack.path_join("maps")
	var pin: String = FileAccess.get_sha256(root_path.path_join(PACK.MANIFEST_NAME))
	check(catalog.load_catalog(root_path, pin), "catalog loads")
	var plain = open(catalog, pin)
	var pairs: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = 5232224
	var origins: Array = plain.source_origins.values()
	origins.sort()
	while pairs.size() < PAIRS:
		var from: Vector2i = origins[random.randi_range(0, origins.size() - 1)] - plain.coordinates.origin + Vector2i(random.randi_range(0, 63), random.randi_range(0, 63))
		var to: Vector2i = from + Vector2i(random.randi_range(-60, 60), random.randi_range(-60, 60))
		if plain._cell_allowed(from) and plain._cell_allowed(to) and not plain.line_clear(plain.cell_to_world(from), plain.cell_to_world(to)):
			pairs.append([plain.cell_to_world(from), plain.cell_to_world(to)])
	var found: int = 0
	var peak: int = 0
	var plain_peak: int = 0
	var computes: int = 0
	var waits: int = 0
	for pair: Array in pairs:
		FIELD.clear_small_obstacle_cache()
		var alone = open(catalog, pin)
		var expected: Dictionary = {"pending":true, "work":{}}
		while expected.pending:
			var began: int = Time.get_ticks_usec()
			expected = alone.hunt_path_step(pair[0], pair[1], expected.work)
			plain_peak = maxi(plain_peak, Time.get_ticks_usec() - began)
		alone.close()
		FIELD.clear_small_obstacle_cache()
		var field = open(catalog, pin)
		var far = FAR.new()
		far._from = pair[0]
		far._goal = pair[1]
		var step: Dictionary = {"pending":true}
		var deadline: int = Time.get_ticks_msec() + 20000
		while step.pending and Time.get_ticks_msec() < deadline:
			var began: int = Time.get_ticks_usec()
			if far._ground_ready(field):
				step = far.small_step(field, pair[0], pair[1], far._work)
				if step.pending: far._work = step.work
			else: waits += 1
			peak = maxi(peak, Time.get_ticks_usec() - began)
			await process_frame
		check(not step.pending and step.path == expected.path, "the same route %s" % str(pair))
		found += int(not step.pending and not (step.path as PackedVector2Array).is_empty())
		computes += int(field.small_obstacle_metrics.main_computes)
		far.stop()
		field.close()
	check(found > 0, "some of the routes exist")
	check(computes == 0, "no ground is worked out on the main thread (%d)" % computes)
	# Given up in the middle of a read, then the map goes away.
	var gone = open(catalog, pin)
	FIELD.clear_small_obstacle_cache()
	var given_up = FAR.new()
	given_up._from = pairs[0][0]
	given_up._goal = pairs[0][1]
	check(not given_up._ground_ready(gone), "a read is under way")
	given_up.stop()
	gone.close()
	check(given_up._ground._task < 0 and given_up._ground.JOBS.pending_count() >= 1, "a read given up is kept until it ends")
	given_up._ground.JOBS.finish()
	report = {"pairs":PAIRS, "found":found, "waits":waits, "peak_ms":peak / 1000.0, "peak_alone_ms":plain_peak / 1000.0, "main_computes":computes}
	print("AUTO_FAR_GROUND_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "report":report}))
	quit(0 if failures.is_empty() else 1)
