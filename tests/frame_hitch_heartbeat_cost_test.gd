extends SceneTree
## The 5 s gameplay heartbeat (frame_hitch_probe.gd, 523.1250 phone:
## diag.heartbeat 6.4 ms in one frame) no longer walks every shared UI frame's
## weak reference for one byte count, and its busiest-operation lists no longer
## sort every operation of the window with a script comparator. Checks that:
##   * page_cache.owned_bytes() equals stats().cache_owned_bytes through
##     stores, leases, releases and evictions;
##   * the heartbeat's uipage_mb field is unchanged;
##   * take_window() gives the same cpu_top/detail_top strings as a full sort;
##   * alive_fields() no longer grows with the shared frame count.
##   godot --headless --path <repo> --script res://tests/frame_hitch_heartbeat_cost_test.gd
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const PAGES = preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
const FRAMES: int = 4000
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FRAME_HITCH_HEARTBEAT_COST_FAIL: " + label)

func _initialize() -> void: call_deferred("_run")

func _ms(callable: Callable, runs: int = 15) -> float:
	var times: Array = []
	for i: int in runs:
		var started: int = Time.get_ticks_usec()
		callable.call()
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
	times.sort()
	return snappedf(times[times.size() / 2], 0.001)

## The previous take_window() lists (full sort, largest first).
static func _sorted_top(sections: Dictionary, details: Dictionary, top: int, seconds: float) -> Array:
	var parts: Array = []
	for key: String in sections: parts.append([key, int(sections[key])])
	parts.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var names: PackedStringArray = []
	for part: Array in parts.slice(0, top): names.append("%s:%d" % [part[0], int(float(part[1]) / 1000.0 / seconds)])
	var detail_parts: Array = []
	for key: String in details: detail_parts.append([key, int(details[key][0]), int(details[key][1])])
	detail_parts.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var detail_names: PackedStringArray = []
	for part: Array in detail_parts.slice(0, maxi(top, 8)): detail_names.append("%s:%d*%d" % [part[0], int(float(part[1]) / 1000.0 / seconds), int(round(float(part[2]) / seconds))])
	return [",".join(names), ",".join(detail_names)]

func _window(count: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var used: Dictionary = {}
	FRAME_HITCH._window_details.clear()
	FRAME_HITCH._window_sections.clear()
	for i: int in count:
		var usec: int = rng.randi_range(0, 50000000)
		while used.has(usec): usec += 1
		used[usec] = true
		FRAME_HITCH._window_details["detail.%d" % i] = [usec, rng.randi_range(1, 900)]
	for i: int in mini(count, 25):
		var usec: int = rng.randi_range(0, 9000000)
		while used.has(usec): usec += 1
		used[usec] = true
		FRAME_HITCH._window_sections["section%d" % i] = usec
	FRAME_HITCH._window_frames = 300
	FRAME_HITCH._window_usec = 5000000

func _run() -> void:
	# Window lists: same strings as the full sort (distinct totals).
	var same: bool = true
	for case: Array in [[0, 1], [3, 2], [8, 3], [40, 4], [300, 5]]:
		_window(int(case[0]), int(case[1]))
		var expected: Array = _sorted_top(FRAME_HITCH._window_sections, FRAME_HITCH._window_details, 4, 5.0)
		var result: Dictionary = FRAME_HITCH.take_window()
		if result.cpu_top != expected[0] or result.detail_top != expected[1]: same = false
	check(same, "take_window() lists equal a full sort")
	_window(300, 9)
	var keys: Array[String] = FRAME_HITCH._top_keys(FRAME_HITCH._window_details, 8, true)
	check(keys.size() == 8, "eight busiest details")
	FRAME_HITCH._window_details.clear()
	FRAME_HITCH._window_sections.clear()
	# Owned page bytes through the cache lifecycle.
	PAGES.reset()
	var owner_a: int = 101
	var owner_b: int = 202
	var agree: bool = true
	var images: Array[Image] = []
	for i: int in 6:
		var image := Image.create(64 + i * 8, 64, false, Image.FORMAT_RGBA8)
		images.append(image)
		PAGES.store_page("page|test|%d" % i, owner_a if i % 2 == 0 else owner_b, image)
		agree = agree and PAGES.owned_bytes() == int(PAGES.stats().cache_owned_bytes)
	PAGES.release(owner_a, ["page|test|0", "page|test|2", "page|test|4"])
	agree = agree and PAGES.owned_bytes() == int(PAGES.stats().cache_owned_bytes)
	PAGES.trim_idle(0)
	agree = agree and PAGES.owned_bytes() == int(PAGES.stats().cache_owned_bytes)
	PAGES.release(owner_b, ["page|test|1", "page|test|3", "page|test|5"])
	PAGES.trim_idle(0)
	agree = agree and PAGES.owned_bytes() == int(PAGES.stats().cache_owned_bytes) and PAGES.owned_bytes() == 0
	check(agree, "owned_bytes() equals stats().cache_owned_bytes")
	var page := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	PAGES.store_page("page|test|big", owner_a, page)
	var fields: Dictionary = PROBE.alive_fields("aden_world")
	check(int(fields.uipage_mb) == int(PAGES.stats().cache_owned_bytes) / 1048576 and int(fields.uipage_mb) == 4, "the heartbeat uipage_mb field is unchanged")
	# Cost with many shared frames.
	var empty_ms: float = _ms(func() -> void: PROBE.alive_fields("aden_world"))
	var textures: Array = []
	for i: int in FRAMES:
		var texture := ImageTexture.new()
		textures.append(texture)
		PAGES.register_frame("frame|test|%d" % i, texture)
	var stats_ms: float = _ms(func() -> void: PAGES.stats())
	var many_ms: float = _ms(func() -> void: PROBE.alive_fields("aden_world"))
	check(many_ms <= empty_ms + 0.5, "alive_fields() does not grow with %d shared frames (%.3f -> %.3f ms; stats() %.3f ms)" % [FRAMES, empty_ms, many_ms, stats_ms])
	_window(300, 11)
	var sort_ms: float = _ms(func() -> void: _sorted_top(FRAME_HITCH._window_sections, FRAME_HITCH._window_details, 4, 5.0))
	var take_ms: float = _ms(func() -> void:
		_window(300, 11)
		FRAME_HITCH.take_window())
	var fill_ms: float = _ms(func() -> void: _window(300, 11))
	PAGES.release(owner_a, ["page|test|big"])
	PAGES.trim_idle(0)
	print("FRAME_HITCH_HEARTBEAT_COST_RESULT " + JSON.stringify({"checks": checks, "failures": failures,
		"alive_fields_ms": {"no_frames": empty_ms, "frames_%d" % FRAMES: many_ms}, "page_stats_ms": stats_ms,
		"window_lists_ms": {"full_sort": sort_ms, "take_window_minus_fill": snappedf(take_ms - fill_ms, 0.001)}}))
	quit(0 if failures.is_empty() else 1)
