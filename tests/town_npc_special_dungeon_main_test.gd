extends SceneTree
## User 523.1883 (오렌 마을 screenshot, 2000x897): "[잡화상인] 세린" stood twice a
## few cells apart and the selection ring sat on empty ground beside one of
## them. The 523 EarthObjectSpawn table has, next to 오렌's and 기란's own
## 잡화상인 and 아덴상단, a second spawn of each on a Territories row the
## original names "[특수던전전용] ..." (special dungeon only: 23982, 23992,
## 24752, 24762). Those are the special dungeon's copies, not town NPCs; the
## field no longer places them. Actual Main with the installed original 523
## pack: no placed NPC stands on a special-dungeon-only territory, the four
## are skipped as special_dungeon_only, 오렌 keeps its own 잡화상인 (spawn 124)
## and 아덴상단 (115), 기란 its 잡화상인 (822) and 아덴상단, and no other
## spawn changed (every placed NPC is still placed). Without the pack: SKIPPED.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SPECIAL: Array[int] = [23982, 23992, 24752, 24762]
const KEPT: Array[int] = [124, 115, 822]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TOWN_NPC_SPECIAL_DUNGEON_FAIL ", label)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.save_timer = -100000
	check(QA.enter_game(w), "actual Main enters")
	for i: int in 60: await process_frame
	var ran: bool = w.field_map != null and DEF.row_count("EarthObjectSpawn") > 0
	var report: Dictionary = {}
	if ran:
		var spawns: Array = w.field_map.data.get("npc_spawn", [])
		var ids: Dictionary = {}
		for record: Dictionary in spawns: ids[int(record.get("source523_earth_object_spawn_id", -1))] = record
		var on_special: Array = []
		for record: Dictionary in spawns:
			var spawn: Dictionary = DEF.row("EarthObjectSpawn", int(record.get("source523_earth_object_spawn_id", -1)))
			var territory: Dictionary = DEF.row("Territories", int(spawn.get("TerritoriesID", -1)))
			if str(territory.get("Name", "")).begins_with("[특수던전전용]"): on_special.append(int(spawn.get("ID", -1)))
		check(on_special.is_empty(), "no placed NPC stands on a special-dungeon-only territory: " + str(on_special))
		for id: int in SPECIAL: check(not ids.has(id), "special dungeon copy %d is not placed" % id)
		for id: int in KEPT: check(ids.has(id), "the town's own NPC %d stays placed" % id)
		var summary: Dictionary = w.field_map.get_meta("current523_town_npc_summary", {})
		check(int(summary.get("skipped", {}).get("special_dungeon_only", 0)) == SPECIAL.size(), "the four are skipped as special_dungeon_only: " + str(summary.get("skipped")))
		var oren_merchants: int = 0
		for record: Dictionary in spawns:
			var cell: Array = record.get("source_position", [0, 0])
			if absi(int(cell[0]) - 34060) <= 20 and absi(int(cell[1]) - 32282) <= 20 and str(record.get("name", "")) == "[잡화상인] 세린": oren_merchants += 1
		report = {"placed": spawns.size(), "skipped": summary.get("skipped", {}), "oren_selin_within_20": oren_merchants}
		check(oren_merchants == 2, "오렌 shows its own two 잡화상인 rows (비니 124, 진진 11321), not three: %d" % oren_merchants)
	w.queue_free()
	await process_frame
	report["checks"] = checks
	report["failures"] = failures
	print("TOWN_NPC_SPECIAL_DUNGEON_RESULT ", JSON.stringify(PRESENCE.partial(report, ran, "special-dungeon NPC copies on actual Main")))
	quit(0 if failures.is_empty() else 1)
