extends SceneTree
## 용의 계곡 삼거리 (Aden Land 4, source 33267,32414) spawn budget.
##
## User report 2026-11-29 (main OTA): "용의 계곡 삼거리만 가면 유난히 렉이 심해."
## That crossroads fills 29 actors of 13 kinds (해골 돌격병/근위병/저격병 and
## their 거대 variants, 오우거, 코카트리스, 흑장로, 질풍의 거대 드레이크) where a
## Giran orc field fills 12 of 4. Every spawn re-read the 523 definition
## selection and hashed the 220 KB world-links manifest about seven times
## (patch523_spawn_policy.settings(), ~1 ms each on PC) and scanned the
## 3,105 spawn views / 1,343 territory links of the Aden shard in each of
## its ~five admissions (~0.6 ms each).
##
## Always: one spawn reads settings once (scope memo; outside a scope every
## call still reads), the indexed row lookup returns exactly what the scan
## returns (repeated, absent, float and edited IDs), and the lookups of a
## dense arrival fit a budget.
## With --source523-pack=<root> (actual Main): teleport to the crossroads and
## check the arrival's measured per-spawn cost and settings reads.
##   godot --headless --path <repo> --script res://tests/dragon_valley_spawn_budget_test.gd [-- --source523-pack=<root>]
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CROSSROADS := [33267, 32414]
const WAIVE := ["NoTeleport","TurnOffAutoForTeleport","NoPurplePushOnDie","NpcBuff","NoTeleportCome","LandPlayerSocketTimeoutSecond","ObjectLazyLoad","IdleTime","UsableCallClan","CompetitionDungeonLand","LandCondition"]
## Settings reads of one spawn before this change (resolved admission x3,
## port, population admit, setup admission x2).
const READS_PER_SPAWN_BEFORE: int = 7
## PC budget for the 140 shard lookups of a 28-spawn arrival (5 per spawn).
const LOOKUP_BUDGET_MS: float = 8.0
## PC ceiling for the average measured spawn attempt on arrival (2026-11-29
## measurement: 38 -> 28 ms per completed spawn, deferral attempts are cheaper).
const SPAWN_AVG_BUDGET_MS: float = 35.0
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DRAGON_VALLEY_SPAWN_BUDGET_FAIL: " + label)

class CountingPopulation extends FieldPopulation:
	var settings_per_spawn: int = READS_PER_SPAWN_BEFORE
	func _take_build_token(_slot: Dictionary) -> bool: return true
	func _spawn_slot_measured(_slot: Dictionary) -> void:
		for i: int in settings_per_spawn: POLICY.settings()

func _initialize() -> void: _run.call_deferred()

func _arg(name: String) -> String:
	for v: String in OS.get_cmdline_user_args():
		if v.begins_with("--" + name + "="): return v.trim_prefix("--" + name + "=")
	return ""

func settings_scope() -> void:
	var before: int = POLICY.settings_reads
	for i: int in 3: POLICY.settings()
	check(POLICY.settings_reads - before == 3, "outside a spawn every settings() call reads and verifies")
	POLICY.begin_settings_scope()
	var first: Dictionary = POLICY.settings()
	first["root"] = "changed by a caller"
	var second: Dictionary = POLICY.settings()
	POLICY.begin_settings_scope()
	POLICY.settings()
	POLICY.end_settings_scope()
	var nested: Dictionary = POLICY.settings()
	POLICY.end_settings_scope()
	check(POLICY.settings_reads - before == 4, "inside one scope settings() reads once (nested scopes share it)")
	check(second.get("root") != "changed by a caller" and nested.get("root") == second.get("root"), "a caller's edit of its copy does not change the reused result")
	before = POLICY.settings_reads
	POLICY.settings()
	check(POLICY.settings_reads - before == 1, "after the scope ends settings() reads again")
	# The population opens the scope around each spawn.
	var population := CountingPopulation.new()
	var slots: Array[Dictionary] = []
	for i: int in 4: slots.append({"region": {"mode": "normal"}, "slot_id": i, "monster": null})
	before = POLICY.settings_reads
	for slot: Dictionary in slots: population._spawn_slot(slot)
	var reads: int = POLICY.settings_reads - before
	evidence["settings_reads_for_4_spawns"] = {"before": READS_PER_SPAWN_BEFORE * 4, "after": reads}
	check(reads == 4, "one settings read per spawn (%d for 4 spawns, was %d)" % [reads, READS_PER_SPAWN_BEFORE * 4])
	check(POLICY._settings_scope == 0 and POLICY._settings_memo.is_empty(), "no scope is left open after the spawns")
	population.free()

class ConditionsProbe extends RefCounted:
	var reads := 0
	var disappear := false
	func pack_conditions(id: int) -> Dictionary:
		reads += 1
		return {"pack":id, "NpcSpawnPackSchedulePeriod":[{"WeeklyOpenTimeGroupID":7, "NaturallyDisappear":disappear}],
			"weekly":{"entities":[{"WeekTypeID":2, "Hours":3, "Minutes":5, "DurationMinutes":10, "ServiceRegionCode":"KR"}]}}

func repeated_conditions() -> void:
	const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
	var first := ConditionsProbe.new()
	var second := ConditionsProbe.new()
	POLICY.begin_settings_scope()
	var joined: Dictionary = POLICY._pack_conditions(first, 7)
	for attempt in 5:
		check(POLICY._pack_conditions(first, 7) == joined, "one pack under the same spawn scope")
	var weekly := SPAWNS.weekly_schedule_from_conditions(joined)
	check(first.reads == 1 and weekly == {"windows":[[2,185,10]], "disappear":false}, "weekly and server checks share one join")
	check(POLICY._pack_conditions(first, 8).pack == 8 and first.reads == 2, "different pack")
	check(POLICY._pack_conditions(second, 8).pack == 8 and second.reads == 1, "different catalog")
	POLICY.end_settings_scope()
	second.disappear = true
	POLICY.begin_settings_scope()
	var refreshed: Dictionary = POLICY._pack_conditions(second, 8)
	POLICY.end_settings_scope()
	check(second.reads == 2 and SPAWNS.weekly_schedule_from_conditions(refreshed).disappear, "next spawn reads current conditions")
	refreshed.DaynightSpawnPack = [{}]
	check(SPAWNS.weekly_schedule_from_conditions(refreshed).is_empty(), "mixed restrictions stay held")
	check(POLICY._conditions_owner == null and POLICY._conditions.is_empty(), "scope releases catalog and conditions")

func row_index() -> void:
	# Shaped like the Aden shard: 3,105 views, one repeated ID, float IDs from
	# JSON, a row without an ID.
	var rows: Array = []
	for i: int in 3105: rows.append({"ID": float(i + 1) if i % 3 == 0 else i + 1, "NpcClassID": 300 + i % 40})
	rows.append({"ID": 77, "NpcClassID": 1})
	rows.append({"NpcClassID": 2})
	var probe: Array[int] = [1, 2, 3, 77, 1500, 3105, 3106, 0, -5]
	var same: bool = true
	for id: int in probe:
		var scanned: Dictionary = POLICY._row_with_id_scan(rows, id)
		var indexed: Dictionary = POLICY.row_with_id(rows, id)
		if scanned.is_empty() != indexed.is_empty() or (not scanned.is_empty() and not is_same(scanned, indexed)): same = false
	check(same, "indexed lookup returns exactly the scanned row (repeated/absent IDs give {})")
	check(POLICY.row_with_id(rows, 77).is_empty(), "a repeated ID chooses no row")
	check(is_same(POLICY.row_with_id(rows, 4), rows[3]), "a JSON float ID matches its integer")
	# A row edited in place after indexing falls back to the scan.
	rows[9]["ID"] = 999999
	check(POLICY.row_with_id(rows, 10).is_empty() and is_same(POLICY.row_with_id(rows, 999999), rows[9]) == is_same(POLICY._row_with_id_scan(rows, 999999), rows[9]), "an ID edited in place is not served from the old index")
	rows[9]["ID"] = 10
	# A changed size rebuilds the index.
	rows.append({"ID": 5000})
	check(is_same(POLICY.row_with_id(rows, 5000), rows[-1]), "an appended row is found")
	var small: Array = [{"ID": 1}, {"ID": 1}]
	check(POLICY.row_with_id(small, 1).is_empty(), "short tables keep the scan")
	# Arrival budget: 28 spawns x 5 admissions x (view + link) lookups.
	var links: Array = []
	for i: int in 1343: links.append({"ID": i + 1})
	var started: int = Time.get_ticks_usec()
	for spawn: int in 28:
		for admission: int in 5:
			POLICY.row_with_id(rows, 1 + (spawn * 97) % 3105)
			POLICY.row_with_id(links, 1 + (spawn * 31) % 1343)
	var indexed_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	for spawn: int in 28:
		for admission: int in 5:
			POLICY._row_with_id_scan(rows, 1 + (spawn * 97) % 3105)
			POLICY._row_with_id_scan(links, 1 + (spawn * 31) % 1343)
	var scan_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
	evidence["arrival_lookups_ms"] = {"scan": snappedf(scan_ms, 0.01), "indexed": snappedf(indexed_ms, 0.01)}
	check(indexed_ms < LOOKUP_BUDGET_MS and indexed_ms < scan_ms, "a dense arrival's shard lookups fit %.0f ms (indexed %.2f ms, scan %.2f ms)" % [LOOKUP_BUDGET_MS, indexed_ms, scan_ms])

func runtime() -> void:
	var base: String = _arg("source523-pack")
	if base.is_empty():
		evidence["runtime"] = "original 523 pack not given (--source523-pack=<root>): crossroads arrival skipped"
		return
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 120: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	if not world.current523_aden_source_active():
		evidence["runtime"] = "original 523 map not active: crossroads arrival skipped"
		world.queue_free(); await process_frame; return
	world.save_timer = -100000
	var reads_before: int = POLICY.settings_reads
	HITCH.take_window()
	var result: Dictionary = world.content523_enter_land(4, [CROSSROADS[0] - 2, CROSSROADS[1] - 2, CROSSROADS[0] + 2, CROSSROADS[1] + 2], WAIVE)
	check(bool(result.get("ok", false)), "teleport to 용의 계곡 삼거리 (%s)" % str(result.get("reason", "")))
	var spawn_usec: int = 0
	var spawn_calls: int = 0
	var counted: Array = [0, 0]
	var frames: int = 0
	var worst_ms: float = 0.0
	var last: int = Time.get_ticks_usec()
	for frame: int in 600:
		world.hp = world.max_hp
		await process_frame
		var now: int = Time.get_ticks_usec()
		if frame > 2: worst_ms = maxf(worst_ms, float(now - last) / 1000.0)
		last = now
		frames += 1
		# Every attempt, straight from the log's row: its printed top twelve
		# dropped the attempts of seconds with other, larger work (36 of 59).
		var row: Array = HITCH._window_details.get("spawn.total", [0, 0])
		if int(row[1]) < int(counted[1]): counted = [0, 0] # the game's own heartbeat emptied it
		spawn_usec += int(row[0]) - int(counted[0])
		spawn_calls += int(row[1]) - int(counted[1])
		counted = row.duplicate()
	var alive: int = 0
	for monster: Node in world.monsters_root.get_children():
		if monster is TwilightMonster and not monster.dead: alive += 1
	var reads: int = POLICY.settings_reads - reads_before
	var average_ms: float = float(spawn_usec) / 1000.0 / maxf(1.0, float(spawn_calls))
	evidence["runtime"] = {"alive": alive, "spawn_calls": spawn_calls, "spawn_avg_ms": snappedf(average_ms, 0.1),
		"settings_reads": reads, "worst_frame_ms": snappedf(worst_ms, 0.1), "frames": frames}
	check(alive >= 20, "the crossroads fills its dense population (%d alive)" % alive)
	# Attempts include frame-budget/bank deferrals; actor setups outside a
	# population spawn (summons) still read per call.
	check(spawn_calls == 0 or reads <= spawn_calls * 2, "settings reads stay about one per spawn attempt (%d reads, %d attempts, was ~%d per attempt)" % [reads, spawn_calls, READS_PER_SPAWN_BEFORE])
	check(spawn_calls == 0 or average_ms < SPAWN_AVG_BUDGET_MS, "average spawn on arrival under %.0f ms (%.1f ms)" % [SPAWN_AVG_BUDGET_MS, average_ms])
	world.queue_free()
	for frame: int in 3: await process_frame

func _run() -> void:
	settings_scope()
	repeated_conditions()
	row_index()
	await runtime()
	print("DRAGON_VALLEY_SPAWN_BUDGET_RESULT " + JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "crossroads arrival on actual Main")))
	quit(0 if failures.is_empty() else 1)
