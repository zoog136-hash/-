extends SceneTree
## Per-frame work that only needs a lookup:
## - map objects pick the shown frame by a binary search over precomputed
##   frame end times, with the same answer as walking every frame's duration;
## - an ordinary monster's AI tick does not read its effective max HP for the
##   boss-only enrage check.
const OBJECTS = preload("res://scripts/maps/current523_bank_objects.gd")
const PRESENTATION = preload("res://scripts/animation/source_presentation_policy.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr(message)

func walk(frames: Array, total: float, clock: float) -> int:
	var time: float = fmod(clock, total)
	for index: int in frames.size():
		var length: float = PRESENTATION.duration(frames[index])
		if time < length: return index
		time -= length
	return frames.size() - 1

func run() -> void:
	var objects: Node2D = OBJECTS.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var mismatches: int = 0
	var samples: int = 0
	var boundaries: int = 0
	var boundary_far: int = 0
	for trial: int in 40:
		var frames: Array = []
		var total: float = 0.0
		var ends := PackedFloat64Array()
		for i: int in rng.randi_range(1, 14):
			# Whole-tick durations like the originals, some zero-length frames.
			var d: float = 0.0 if rng.randf() < 0.15 else float(rng.randi_range(1, 12)) / 30.0
			frames.append({"duration":d} if rng.randf() < 0.5 else {"presentation_duration":d, "duration":9.0})
			total += PRESENTATION.duration(frames[-1])
			ends.append(total)
		if total <= 0.0: continue
		var sprite: Dictionary = {"frames":frames, "total":total, "frame_ends":ends, "static":false}
		for step: int in 60:
			objects._clock = rng.randf_range(0.0, total * 3.0)
			samples += 1
			if objects._frame_index(sprite) != walk(frames, total, objects._clock): mismatches += 1
		# Exact frame boundaries: the walk subtracts lengths one by one, the
		# search compares with running sums; the two may round a boundary
		# differently by one ulp, so a boundary may show either neighbour.
		for end_index: int in ends.size():
			objects._clock = ends[end_index]
			boundaries += 1
			var got: int = objects._frame_index(sprite)
			var time: float = fmod(objects._clock, total)
			var start: float = ends[got] - PRESENTATION.duration(frames[got])
			# The chosen frame must cover the time (to rounding) and be shown.
			if PRESENTATION.duration(frames[got]) <= 0.0 or time < start - 1e-9 or time > ends[got] + 1e-9: boundary_far += 1
	check(samples > 1000 and mismatches == 0, "binary search equals the duration walk: %d mismatches of %d" % [mismatches, samples])
	check(boundaries > 100 and boundary_far == 0, "at exact boundaries the frame covers the time: %d bad of %d" % [boundary_far, boundaries])
	var legacy: Dictionary = {"frames":[{"duration":0.1},{"duration":0.2}], "total":0.3, "static":false}
	objects._clock = 0.15
	check(objects._frame_index(legacy) == 1, "a sprite without frame ends still walks")
	objects.free()
	var monster_source: String = FileAccess.get_file_as_string("res://scripts/monster.gd")
	check(monster_source.contains("AI_POLICY.should_enrage(is_boss, hp, max_hp if is_boss else 0, enrage_settings)"), "non-boss enrage check skips max HP")
	var policy: Script = load("res://scripts/monsters/monster_ai_policy.gd")
	check(policy.call("should_enrage", false, 1, 100, {}) == false and policy.call("should_enrage", false, 1, 0, {}) == false, "a non-boss never enrages whatever the max HP")
	print("FRAME_SCAN_REDUCTIONS_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
