extends SceneTree
## A slow frame's record names the texture memory it added and its draw calls,
## and a boss fight keeps its own slow frames (frame_hitch_draws.gd), in the
## phone's report. No pack bytes.
##   godot --headless --path <repo> --script res://tests/frame_hitch_draws_test.gd
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BANDS = preload("res://scripts/boot/frame_hitch_bands.gd")
const DRAWS = preload("res://scripts/boot/frame_hitch_draws.gd")
const REPORT = preload("res://scripts/boot/performance_report_session.gd")
const MB := 1048576
var checks: int = 0
var failures: Array[String] = []
var at: int = 0
var memory: int = 0
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FRAME_HITCH_DRAWS_FAIL: ", label)

class Boss extends Node2D:
	var dead: bool = false
	var is_boss: bool = true
	var source_m_npc_id: int = 0

class World extends Node:
	var player := Node2D.new()
	var monsters_root := Node.new()
	var asked: int = 0

func _initialize() -> void:
	run()
	print("FRAME_HITCH_DRAWS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func reset() -> void:
	HITCH.reset_for_test(OS.get_user_data_dir().path_join("frame_hitch_draws_test"))
	BANDS.reset_for_test()
	DRAWS.reset_for_test()
	HITCH.configure_draw_delivery(true)
	at = maxi(1, HITCH.now() - 1000000000)
	memory = 100 * MB
	DRAWS._close(at, memory)
	HITCH.frame_at_for_test(at)

## One frame of `total` µs that draws for `render` µs and adds `added` bytes;
## closed in the probe's order.
func frame(total: int, added: int = 0, draws: int = 200, render: int = 3000, near: bool = false, world: Node = null) -> void:
	if near: HITCH.count_untrailed("boss.near")
	HITCH.process_tail_at_for_test(at + 4000)
	HITCH.draw_at_for_test(true, at + 5000)
	HITCH.draw_at_for_test(false, at + 5000 + render)
	HITCH.scene_dispatch_at_for_test(false, at + total - 1000)
	at += total
	memory += added
	DRAWS._close(at, memory, world, draws)
	BANDS._close(at)
	HITCH.frame_at_for_test(at)

func run() -> void:
	reset()
	for i: int in 50: frame(16667, MB)
	check(DRAWS.summary().is_empty(), "an ordinary frame keeps nothing")
	# Three slow frames: an upload, a first shader use, the GPU behind.
	frame(60000, 8 * MB, 210, 50000)
	frame(120000, 0, 215, 110000)
	frame(140000, 1000, 900, 9000)
	var kept: Dictionary = DRAWS.summary()
	check(kept.uploads == [[0, 0, 0, 0, 0], [1, 60000, 50000, 8192, 210], [0, 0, 0, 0, 1115]], "uploads by band: %s" % [kept.uploads])
	check(kept.longest == [[53, 140000, 0, 900], [52, 120000, 0, 215]], "the longest frames: %s" % [kept.longest])
	var worst: Array = HITCH.summary().worst
	check(worst.map(func(row: Dictionary) -> int: return int(row.frame)) == kept.longest.map(func(row: Array) -> int: return row[0]), "with the frame numbers of the hitch record")
	check(kept.fights.is_empty(), "without a boss there is no fight")
	frame(40000, -20 * MB)
	check(DRAWS.summary().uploads[0] == [0, 0, 0, 0, 200], "released textures are no upload")
	for i: int in 30: frame(101000 + i, 0)
	check(DRAWS.summary().longest.size() == DRAWS.LONGEST and DRAWS.summary().longest[0][1] == 140000 and DRAWS.summary().longest[-1][1] == 101020, "the longest are kept, longest first")

	# Work outside slow frames is totalled over the session.
	reset()
	for taken: int in [4, 1, 3]:
		HITCH.count("population.far_released", taken)
		HITCH.detail("population.far_release", HITCH.now() - 1000 * taken)
		frame(16000)
	for i: int in 5: frame(16000)
	var totals: Array = DRAWS.summary().totals
	check(totals.size() == 1 and totals[0].slice(0, 3) == ["population.far_release", 3, 8] and totals[0][3] >= 8000 and totals[0][4] >= 4000 and totals[0][4] < totals[0][3], "far monsters taken back in ordinary frames: %s" % [totals])
	check(FileAccess.get_file_as_string("res://scripts/maps/source_population.gd").contains("FRAME_HITCH.detail(\"population.far_release\"") and FileAccess.get_file_as_string("res://scripts/maps/source_population.gd").contains("FRAME_HITCH.count(\"population.far_released\""), "under the names the field records")
	var told: Dictionary = REPORT.clean_snapshot({"session":"x", "hitch_log":{"draws":{"totals":totals + [["/sdcard/secret", 1, 1, 1, 1]]}}}).hitch_log.draws
	check(told.totals == totals and not JSON.stringify(told).contains("secret"), "in the report, alone too")

	# So is a named call: who published the whole HUD, and why.
	reset()
	DRAWS.ran("hud.full.load", HITCH.now() - 3000)
	for i: int in 2: DRAWS.ran("hud.full.outside", HITCH.now() - 5000)
	totals = DRAWS.summary().totals
	check(totals.map(func(row: Array) -> Array: return row.slice(0, 3)) == [["hud.full.outside", 2, 2], ["hud.full.load", 1, 1]] and totals[0][3] >= 10000 and totals[0][4] >= 5000 and totals[0][4] < totals[0][3], "calls by name, the longest first: %s" % [totals])
	DRAWS.ran(DRAWS.REFUSED + "pending", HITCH.now())
	for i: int in 200: DRAWS.ran("hud.full.name%d" % i, HITCH.now())
	check(DRAWS._watched.size() == DRAWS.TOTAL_NAMES and DRAWS.summary().totals.size() == DRAWS.TOTALS and DRAWS.summary().totals[0][0] == DRAWS.REFUSED + "pending" and DRAWS.summary().totals[1][0] == "hud.full.outside", "a bounded number of names, the refusals always")
	check(REPORT.clean_snapshot({"session":"x", "hitch_log":{"draws":DRAWS.summary()}}).hitch_log.draws.totals == DRAWS.summary().totals, "all of them in the report")

	# A fight.
	reset()
	var world := World.new()
	for spot: Array in [[7, 900.0, false], [8, 200.0, false], [9, 50.0, true]]:
		var boss := Boss.new()
		boss.source_m_npc_id = spot[0]; boss.position.x = spot[1]; boss.dead = spot[2]
		world.monsters_root.add_child(boss)
	world.monsters_root.add_child(Node2D.new())
	root.add_child(world); world.add_child(world.player); world.add_child(world.monsters_root)
	check(DRAWS.nearest_boss(world) == 8 and DRAWS.nearest_boss(null) == 0, "the nearest living boss names the fight")
	frame(90000, MB, 200, 3000)
	HITCH.detail("cooked.page_upload", HITCH.now() - 21000)
	HITCH.detail("cooked.page_demand_read", HITCH.now() - 9000)
	for name: String in ["a", "b", "c"]: HITCH.detail(name, HITCH.now() - 100)
	frame(70000, 4 * MB, 250, 30000, true, world)
	for i: int in 20: frame(16000, 0, 200, 3000, true, world)
	for i: int in 6: frame(34000 + i, 0, 200, 3000, true, world)
	frame(105000, 0, 260, 90000, true, world)
	for i: int in 700: frame(16000, 0, 200, 3000, true, world)
	for i: int in 5: frame(50000 + i, MB, 220, 20000, true, world)
	var fight: Dictionary = DRAWS.summary().fights[0]
	check(DRAWS.summary().fights.size() == 1 and fight.npc == 8 and fight.frames == 733 and fight.over_33ms == 13 and fight.over_100ms == 1 and fight.tex_kb == 9 * 1024, "one fight: %s" % [fight])
	check(fight.first.map(func(row: Dictionary) -> int: return row.usec) == [105000, 70000, 34005, 34004] and fight.later.map(func(row: Dictionary) -> int: return row.usec) == [50004, 50003, 50002], "its first seconds and the rest apart")
	var opening: Dictionary = fight.first[1]
	check(opening.after_ms == 0 and opening.tex_kb == 4096 and opening.draw_calls == 250 and opening.phases[2] == 30000 and opening.details.size() == DRAWS.DETAILS and opening.details[0][0] == "cooked.page_upload" and opening.details[0][1] >= 21000, "the frame it appeared in: %s" % [opening])
	var sum: int = 0
	for value: int in opening.phases: sum += value
	check(sum == 70000, "the phases are the whole frame")
	# Where the whole fight's time went, quick frames too.
	check(fight.phases.size() == BANDS.PHASES.size() and fight.phases.reduce(func(total: int, value: int) -> int: return total + value, 0) == fight.usec, "the phases of the fight are its whole time: %s" % [fight.phases])
	check(fight.phases[2] == 30000 + 90000 + 5 * 20000 + 726 * 3000 and fight.draw_calls == 250 + 260 + 5 * 220 + 726 * 200 and fight.has("nodes") and fight.sampled == 183, "its draws: %s" % [fight])
	# A short gap is the same fight, a long one another.
	for i: int in 10: frame(1000000)
	frame(16000, 0, 200, 3000, true, world)
	check(DRAWS.summary().fights.size() == 1, "10 s away is the same fight")
	for i: int in 21: frame(1000000)
	for i: int in DRAWS.FIGHTS:
		frame(40000 + i, 0, 200, 3000, true, world)
		for j: int in 21: frame(1000000)
	var fights: Array = DRAWS.summary().fights
	check(fights.size() == DRAWS.FIGHTS and fights[0].first[0].usec == 105000 and fights[-1].first[0].usec == 40000 + DRAWS.FIGHTS - 1 and fights[1].first[0].usec == 40001, "the calmest fight makes room: %s" % [fights.map(func(row: Dictionary) -> int: return row.first[0].usec)])
	HITCH.enabled = false
	frame(500000, MB, 200, 3000, true, world)
	HITCH.enabled = true
	check(DRAWS.summary().fights == fights, "a disabled record keeps nothing")

	var told_fights: Dictionary = DRAWS.summary()
	reset()
	for i: int in 40:
		HITCH.add("world", HITCH.now() - 5000)
		HITCH.add("monsters", HITCH.now() - 9000)
		HITCH.detail("cast.total", HITCH.now() - 2000)
		frame(20000, 0, 300, 3000, true, world)
	var shares: Dictionary = DRAWS.summary().fights[0]
	check(shares.sections.map(func(row: Array) -> String: return row[0]) == ["monsters", "world"] and shares.sections[0][1] >= 360000 and shares.sections[0][1] < 400000, "its sections, the longest first: %s" % [shares.sections])
	check(shares.sampled == 10 and shares.details.size() == 1 and shares.details[0][0] == "cast.total" and shares.details[0][1] >= 20000 and shares.details[0][1] < 30000, "its details in one frame of four: %s" % [shares.details])

	# The slowest automatic steps name their casts and stages.
	reset()
	for usec: int in [30000, 45000, 90000, 50000, 70000]:
		HITCH.count_untrailed("cast.%d" % usec)
		HITCH.count_untrailed("save.run.sync")
		HITCH.count_untrailed("map.object_ticks_skipped", 5)
		HITCH.detail("cast.pay", HITCH.now() - usec / 2)
		HITCH.detail("cast.total", HITCH.now() - usec + 1000)
		HITCH.detail("world.auto_slots", HITCH.now() - usec)
		frame(usec + 10000)
	for i: int in 9: frame(16000)
	var work: Array = DRAWS.summary().work
	check(work.map(func(row: Dictionary) -> int: return int(row.usec) / 10000) == [9, 7, 5] and work.all(func(row: Dictionary) -> bool: return row.name == "world.auto_slots"), "the three slowest, slowest first: %s" % [work])
	check(work[0].counts == [["cast.90000", 1], ["save.run.sync", 1]] and work[0].details.map(func(row: Array) -> String: return row[0]) == ["cast.total", "cast.pay"] and work[0].frame_usec == 100000, "what ran in its frame: %s" % [work[0]])
	var kept_work: Array = REPORT.clean_snapshot({"session":"x", "hitch_log":{"draws":{"work":work + [{"name":"/sdcard/secret"}]}}}).hitch_log.draws.work
	check(JSON.stringify(kept_work) == JSON.stringify(work) or kept_work.size() == 3 and kept_work[0].counts == work[0].counts and kept_work[0].details == work[0].details and not JSON.stringify(kept_work).contains("secret"), "in the report")

	# The report.
	var raw: Dictionary = {"draws":told_fights}
	raw.draws["private"] = "secret"
	raw.draws.fights[0]["name"] = "secret"
	raw.draws.fights[0].first[0]["details"] = [["/sdcard/secret", 5], ["fine", "secret"], "secret"]
	raw.draws.longest.append(["secret"])
	raw.draws.uploads[0][0] = "secret"
	var first: Dictionary = REPORT.clean_snapshot({"session":"x", "hitch_log":raw}).hitch_log.draws
	check(not JSON.stringify(first).contains("secret") and first.fights[0].first[0].details == [["fine", 0]], "labels and numbers only")
	check(first.fights[0].first[1].phases.keys() == BANDS.PHASES and int(first.fights[0].first[1].phases.render) == 30000, "every phase is named")
	var again: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session":"x", "hitch_log":{"draws":first}}))).hitch_log.draws
	check(JSON.stringify(JSON.parse_string(JSON.stringify(first))) == JSON.stringify(again), "a recovered report keeps them")
	check(not REPORT.clean_snapshot({"session":"x", "hitch_log":{"draws":{}}}).hitch_log.has("draws"), "nothing to say, nothing written")
	var phases: Array = BANDS.PHASES.map(func(_name: String) -> int: return 999999999)
	var row: Dictionary = {"usec":999999999, "after_ms":999999999, "tex_kb":999999999, "draw_calls":999999, "phases":phases, "details":[]}
	for i: int in 9: row.details.append(["m".repeat(48), 999999999])
	var full: Dictionary = {"npc":999999, "at_s":999999, "frames":999999999, "usec":999999999999, "over_33ms":999999999, "over_100ms":999999999, "tex_kb":999999999, "first":[], "later":[]}
	for i: int in 9: full.first.append(row); full.later.append(row)
	full.merge({"phases":phases, "draw_calls":999999999, "drawn":999999999, "nodes":999999999, "sampled":999999999, "sections":[], "details":[]})
	for i: int in 40: full.sections.append(["m".repeat(48), 999999999999]); full.details.append(["m".repeat(48), 999999999999])
	var busy: Dictionary = {"name":"world.auto_slots", "usec":999999999, "frame_usec":999999999, "at_s":999999, "details":[], "counts":[]}
	for i: int in 40: busy.details.append(["m".repeat(48), 999999999, 999999]); busy.counts.append(["m".repeat(48), 999999])
	var large: Dictionary = {"longest":[], "uploads":[], "fights":[], "work":[]}
	for i: int in 40: large.work.append(busy)
	for i: int in 40: large.longest.append([999999999, 999999999, 999999999, 999999]); large.uploads.append([999999999, 999999999999, 999999999999, 999999999, 999999999]); large.fights.append(full)
	var cleaned: Dictionary = REPORT.clean_snapshot({"session":"x", "hitch_log":{"draws":large}})
	evidence["largest_bytes"] = JSON.stringify(cleaned.hitch_log.draws).length()
	check(evidence.largest_bytes < 32768, "bounded in the report: %d" % evidence.largest_bytes)
	# Too large with them: the shares and steps go first, then all of it.
	var shorter: Dictionary = cleaned.hitch_log.draws.duplicate(true)
	check(DRAWS.shorten(shorter) and not shorter.has("work") and not shorter.fights[0].has("sections") and shorter.fights[0].first.size() == DRAWS.FIRST_ROWS and not DRAWS.shorten(shorter), "the slow frames stay longest")
	# A report that would be too large with them is written without them.
	var directory: String = OS.get_user_data_dir().path_join("frame_hitch_draws_report")
	var session: String = "2026-12-24T000000Z-" + "a".repeat(24)
	var report: Dictionary = {"schema":1, "session":session, "hitch_log":{"draws":cleaned.hitch_log.draws, "frames":5}, "rest":"x".repeat(REPORT.MAX_REPORT_BYTES - 4000)}
	check(REPORT.write_private(directory, report), "a report over the limit is still written")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(REPORT._file_name(session))))
	check(saved is Dictionary and int(saved.hitch_log.frames) == 5 and not saved.hitch_log.has("draws"), "without its newest part")
	DirAccess.remove_absolute(directory.path_join(REPORT._file_name(session)))

	# What an ordinary frame pays.
	reset()
	var times: Array = []
	for round: int in 15:
		var started: int = Time.get_ticks_usec()
		for i: int in 1000: DRAWS.close_frame(world)
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
	times.sort()
	evidence["ordinary_frame_usec"] = times[7]
	check(times[7] < 50.0, "an ordinary frame costs microseconds: %s" % times[7])
	# And a frame of a fight, with a busy frame's sections and details.
	HITCH._details.clear()
	for i: int in 16: HITCH.add("section%d" % i, HITCH.now())
	for i: int in 90: HITCH.detail("detail%d" % i, HITCH.now())
	HITCH.count_untrailed("boss.near")
	times.clear()
	for round: int in 15:
		var started: int = Time.get_ticks_usec()
		for i: int in 1000: DRAWS.close_frame(world)
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
	times.sort()
	evidence["fight_frame_usec"] = times[7]
	check(times[7] < 200.0, "a fight's frame too: %s" % times[7])
	world.queue_free()
	HITCH.reset_for_test("user://")
	BANDS.reset_for_test()
	DRAWS.reset_for_test()
