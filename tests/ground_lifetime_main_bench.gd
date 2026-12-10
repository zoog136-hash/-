extends SceneTree
## Manual bench (not a CI check): floor item count and memory with the old
## 600 s floor lifetime and the original LandDropItemCheckNeglectTime 1800 s.
## 1. Auto-hunts on the 523 Aden crossroads field of actual Main for HUNT_SEC
##    wall seconds (pickup as the game does) and samples the items left on the
##    floor: the slope is the unpicked rate (items per minute). No floor item
##    expires inside the window (both lifetimes are longer).
## 2. The steady floor count under a lifetime L is that rate x L. Both counts
##    (600 s and 1800 s) are then placed on the floor of the same Main as real
##    floor drops of the hunted items, and the node count, static memory, RSS
##    and frame process time are measured for each, with the worst case
##    (nothing picked up) and fixed stress counts.
##   godot --headless --path . --script res://tests/ground_lifetime_main_bench.gd -- --source523-pack=<root> [--hunt-sec=300]
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var result: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

static func rss_kb() -> int:
	var out: Array = []
	OS.execute("cat", ["/proc/%d/status" % OS.get_process_id()], out)
	var text: String = str(out[0]) if not out.is_empty() else ""
	for line: String in text.split("\n"):
		if line.begins_with("VmRSS:"): return int(line.split(":")[1].strip_edges().split(" ")[0])
	return -1

func _arg(name: String, fallback: int) -> int:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="): return int(a.get_slice("=", 1))
	return fallback

func _floor(w: Node) -> Array:
	var ids: Array = []
	for id: String in w.ground_loot.records:
		var r: Dictionary = w.ground_loot.records[id]
		if str(r.get("map_id")) == w.ground_loot.current_map and str(r.get("state")) == "ground": ids.append(id)
	return ids

func _sample(w: Node) -> Dictionary:
	return {"floor":_floor(w).size(), "views":w.ground_loot.views.size(), "nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)), "static_mb":snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1), "rss_mb":snappedf(rss_kb() / 1024.0, 0.1)}

## Mean process time per frame (ms, Performance TIME_PROCESS) over n frames.
func _frames(n: int) -> float:
	var total: float = 0.0
	for i: int in n:
		await process_frame
		total += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	return snappedf(total / float(n), 0.001)

func _run() -> void:
	if SOURCE.not_installed():
		print("GROUND_LIFETIME_BENCH_RESULT ", JSON.stringify({"skipped":true, "skip_reason":"needs --source523-pack"}))
		quit(0); return
	var hunt_sec: int = _arg("hunt-sec", 300)
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 30: await process_frame
	QA.enter_game(w)
	await QA.wait_for_aden_source(self, w)
	w.save_timer = -100000
	result["lifetime_now"] = w.ground_loot.lifetime()
	var waive: Array = w.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	w.portal_cooldown = 0.0
	var moved: Dictionary = w.content523_enter_land(4, [33265, 32412, 33269, 32416], waive)
	result["field"] = bool(moved.get("ok", false))
	for i: int in 120: await process_frame
	w._clear_drops()
	w.player.set_auto_enabled(true)
	var seen: Dictionary = {}
	var samples: Array = []
	var started: int = Time.get_ticks_msec()
	var next_sample: int = 0
	while Time.get_ticks_msec() - started < hunt_sec * 1000:
		if int(w.hp) < int(w.max_hp) / 2: w.hp = int(w.max_hp)
		if not w.player.auto_enabled: w.player.set_auto_enabled(true)
		for id: String in w.ground_loot.records:
			if not seen.has(id): seen[id] = (w.ground_loot.records[id] as Dictionary).duplicate(false)
		if Time.get_ticks_msec() - started >= next_sample:
			var s: Dictionary = _sample(w)
			s["t"] = (Time.get_ticks_msec() - started) / 1000
			s["spawned"] = seen.size()
			s["kills"] = int(w.get("kill_count")) if w.get("kill_count") != null else -1
			samples.append(s)
			next_sample += 30000
		await process_frame
	w.player.set_auto_enabled(false)
	var end: Dictionary = _sample(w)
	end["spawned"] = seen.size()
	samples.append(end)
	var minutes: float = hunt_sec / 60.0
	var floor_rate: float = float(end.floor) / minutes
	result["hunt"] = {"seconds":hunt_sec, "samples":samples, "spawned_per_min":snappedf(seen.size() / minutes, 0.01), "left_on_floor_per_min":snappedf(floor_rate, 0.01)}
	# Steady floor counts: rate x lifetime (an item stays its whole lifetime).
	# "picked" uses the measured unpicked rate; "unpicked" assumes nothing is
	# picked up (every spawned drop stays: the worst case); "stress" counts
	# show the per-item cost.
	var spawn_rate: float = seen.size() / minutes
	var counts: Dictionary = {"picked_600":maxi(1, int(ceil(floor_rate * 10.0))), "picked_1800":maxi(1, int(ceil(floor_rate * 30.0))),
		"unpicked_600":maxi(1, int(ceil(spawn_rate * 10.0))), "unpicked_1800":maxi(1, int(ceil(spawn_rate * 30.0))), "stress_100":100, "stress_300":300, "stress_1000":1000}
	result["steady_counts"] = counts
	var names: Array = []
	for r: Dictionary in seen.values():
		if r.get("item_record") is Dictionary and not r.has("physical_item"): names.append(r)
	if names.is_empty():
		for item: Variant in (w.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
			if item is Dictionary and item.get("slot") == "material": names.append({"item_name":str(item.name), "item_record":item}); break
	w._clear_drops()
	for i: int in 60: await process_frame
	var base: Dictionary = _sample(w)
	base["frame_ms"] = await _frames(120)
	result["empty_floor"] = base
	for key: String in counts:
		w._clear_drops()
		for i: int in 30: await process_frame
		var placed: int = 0
		for n: int in int(counts[key]):
			var r: Dictionary = names[n % names.size()]
			var at: Vector2 = w.player.global_position + Vector2(randf_range(-600, 600), randf_range(-600, 600))
			if w.ground_loot.spawn(str(r.item_name), at, 1, "bench", {"item_record":r.item_record}) != null: placed += 1
		for i: int in 60: await process_frame
		var m: Dictionary = _sample(w)
		m["placed"] = placed
		m["frame_ms"] = await _frames(120)
		var t: int = Time.get_ticks_usec()
		for i: int in 20: w.ground_loot.prune()
		m["prune_us"] = (Time.get_ticks_usec() - t) / 20
		result["floor_" + key] = m
	print("GROUND_LIFETIME_BENCH_RESULT ", JSON.stringify(result))
	w.queue_free()
	await process_frame
	quit(0)
