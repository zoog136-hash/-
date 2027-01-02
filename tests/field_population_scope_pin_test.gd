extends SceneTree
## The start field's (Land 4, 아덴) roster records stay kept while other Lands
## use the three-scope limit (phone 523.1380: after three other Lands the
## return to 아덴 rebuilt 1,355 records, pop.roster 0.89 s of a 2.0 s entry).
## Synthetic (always): the kept list with Land 4 first and five later Lands.
## With --source523-pack=<root>, actual Main travels 아덴 -> five other Lands
## -> 아덴 (five other Lands) and the return builds no roster record (pop.roster calls 0).
## A region whose roster lookup is a confirmed empty (the loaded definitions
## give its tuple none: 아덴 has two) is remembered with the kept records and
## not asked again; any other empty lookup is asked again and picks up its
## roster once it is there. The calls are counted inside the return's own
## frame: the frame-window read the CI run failed on (pop.roster [234, 2])
## only saw them when the hitch logger had closed that frame first, so the
## same two lookups passed locally and failed on a slower runner.
const POP = preload("res://scripts/maps/field_population.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## Known landings: the village (입장 텔레포트), 오만의 탑 1층 (1층 포털 도착 좌표),
## 2층 (the 2층 scroll's Locations cell), 기란 감옥 and 수련 던전 (지역 이동 853, 873).
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const ROUTE := [[46952, [32758, 32700, 32796, 32712]], [22792, [32726, 32795, 32731, 32804]], [22802, [32728, 32801, 32732, 32805]], ["m523area:853", []], ["m523area:873", []]]
const TRAVEL = preload("res://scripts/maps/current523_map_teleport.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FIELD_POPULATION_SCOPE_PIN_FAIL: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func scope(land: int) -> Dictionary:
	return {"map_id": "m523_land_%d" % land, "land_id": land, "definitions": {"source_sha256": "fixture"}, "generation": 1, "links": "l", "terrain": "t"}

func synthetic() -> void:
	var population: Node = POP.new()
	population._keep_source_records(scope(4), {"aden": true})
	for land: int in [101, 102, 103, 104, 105]: population._keep_source_records(scope(land), {"land": land})
	var lands: Array = population._source_records_by_scope.map(func(entry: Array) -> int: return int(entry[0].land_id))
	evidence["kept_lands"] = lands
	check(lands.has(4), "아덴 (Land 4) stays kept after five other Lands: " + str(lands))
	check(lands.filter(func(land: int) -> bool: return land != 4) == [103, 104, 105], "other Lands keep the newest three: " + str(lands))
	check(population._take_source_records(scope(4)) == {"aden": true}, "the kept 아덴 records come back for its scope")
	check(population._take_source_records(scope(101)).is_empty(), "an evicted Land has no kept records")
	var other_generation: Dictionary = scope(4)
	other_generation.generation = 2
	population._keep_source_records(scope(4), {"aden": true})
	check(population._take_source_records(other_generation).is_empty(), "a new definition generation never reuses the kept 아덴 records")
	population.free()
	empty_rosters()
	put_away()

static func _source(kind: String, level: float = 1.0) -> Dictionary:
	return {"name": kind, "lv": level, "source_m_current523_final": true, "source_m_catalog_key": kind, "source_m_runtime_host_map": "m", "source_m_allow_contextual": false, "rows": [{"ID": 7.0, "on": true}, 3]}

## Kinds nobody asked for are put away as bytes and come back equal.
func put_away() -> void:
	var population: Node = POP.new()
	var old_pack: Dictionary = _source("old").merged({"source_m_asset_manifest_path": "res://x"}, true)
	population.records = {"host": {"name": "host"}, "met": _source("met"), "far": _source("far", 2.0), "old": old_pack}
	var met: Dictionary = population.record_of("met")
	population._fold_queue = ["met", "far"]
	while not population._fold_queue.is_empty(): population._fold_step()
	check(population.records.keys() == ["host", "met", "old"] and population._folded.keys() == ["far"] and is_same(population.record_of("met"), met), "a kind in use stays the same object, the other is put away")
	var far: Dictionary = population.record_of("far")
	check(var_to_bytes(far) == var_to_bytes(_source("far", 2.0)) and is_same(population.record_of("far"), far) and population.has_record("far") and population.record_kinds() == ["host", "met", "old", "far"], "it comes back with the same keys, order and number types")
	check(population.record_of("none").is_empty() and not population.has_record("none") and not POP._foldable(old_pack, "old"), "an unknown kind has no record, the old pack's is never put away")
	for index: int in POP.USED_KINDS:
		population.records["k%d" % index] = _source("k%d" % index)
		population.record_of("k%d" % index)
	check(not population.records.has("far") and population._used.size() == POP.USED_KINDS and population._fold_queue == ["met"], "past the limit the longest unused kind closes: " + str(population._fold_queue))
	# A Land left before its kinds were put away: the rest follows, and the return gets the bytes.
	population._folded = {}
	population._fold_queue.clear()
	population._keep_source_records(scope(4), {"a": _source("a"), "host": {"name": "host"}})
	population._folded = {}
	for turn: int in 10: population._fold_step()
	check(population._take_source_records(scope(4)).is_empty() and population._reused_folded.keys() == ["a"] and population._reused_folded["a"].slice(3) == ["m", false], "a kept Land's open records are put away, too")
	population.free()

## A stand-in roster lookup: per key, a queue of results.
class Lookups extends RefCounted:
	var answers: Dictionary = {}
	var calls: Array = []
	func lookup(key: String, host: String, contextual: bool) -> Dictionary:
		calls.append([key, host, contextual])
		var queue: Array = answers.get(key, [])
		return queue.pop_front() if not queue.is_empty() else {"record": {}, "reason": "definitions_unavailable", "confirmed": false}

func empty_rosters() -> void:
	var population: Node = POP.new()
	var lookups := Lookups.new()
	population._roster_lookup = lookups.lookup
	var record: Dictionary = {"source_m_current523_final": true, "name": "later"}
	lookups.answers = {"none": [{"record": {}, "reason": "source_spawn_inactive", "confirmed": true}],
		"later": [{"record": {}, "reason": "definitions_unavailable", "confirmed": false}, {"record": record, "reason": "", "confirmed": false}],
		"pair": [{"record": {}, "reason": "source_spawn_inactive", "confirmed": true}, {"record": record, "reason": "", "confirmed": false}]}
	# First population of 아덴.
	population._source_empty_rosters = {}
	population._reused_empty_rosters = {}
	check(population._roster_for("none", "m523_land_4", false).is_empty() and population._roster_for("later", "m523_land_4", false).is_empty(), "both lookups are empty the first time")
	check(population._roster_for("pair", "m523_land_4", false).is_empty(), "a confirmed empty for one allow_contextual value")
	check(population._source_empty_rosters.keys() == [POP._empty_roster_key("none", "m523_land_4", false), POP._empty_roster_key("pair", "m523_land_4", false)],
		"only confirmed empties are remembered, each by key, host and allow_contextual: " + str(population._source_empty_rosters.keys()))
	population._keep_source_records(scope(4), {"kept": true})
	# The return.
	population._source_empty_rosters = {}
	lookups.calls.clear()
	check(population._take_source_records(scope(4)) == {"kept": true}, "the return reuses the kept 아덴 records")
	check(population._roster_for("none", "m523_land_4", false).is_empty(), "the confirmed empty stays empty")
	check(population._roster_for("later", "m523_land_4", false) == record, "a lookup that was empty for another reason is asked again and gets its roster")
	check(population._roster_for("pair", "m523_land_4", true) == record, "the same key with another allow_contextual is its own lookup")
	check(lookups.calls == [["later", "m523_land_4", false], ["pair", "m523_land_4", true]], "only the unconfirmed and the other tuple were asked again: " + str(lookups.calls))
	check(population._source_empty_rosters.has(POP._empty_roster_key("none", "m523_land_4", false)), "the reused confirmed empty is kept for the next return")
	# Dropped together with the kept records.
	population._keep_source_records(scope(4), {"kept": true})
	population._source_empty_rosters = {POP._empty_roster_key("x", "m523_land_101", false): true}
	population._keep_source_records(scope(101), {"land": 101})
	population._source_empty_rosters = {}
	for land: int in [102, 103, 104]: population._keep_source_records(scope(land), {"land": land})
	check(population._take_source_records(scope(101)).is_empty() and population._reused_empty_rosters.is_empty(), "an evicted scope's confirmed empties go with its records")
	var aden_empties: Dictionary = {}
	population._take_source_records(scope(4))
	aden_empties = population._reused_empty_rosters
	check(aden_empties.has(POP._empty_roster_key("none", "m523_land_4", false)), "the pinned 아덴 scope keeps its confirmed empties")
	population._source_records_by_scope.clear()
	check(population._take_source_records(scope(4)).is_empty() and population._reused_empty_rosters.is_empty(), "cleared kept records leave no confirmed empty")
	population.free()
	# The roster's own distinction (no pack needed for these two).
	var unparsed: Dictionary = ROSTER.for_spawn_lookup("not-a-source-key", "m523_land_4", false)
	check(unparsed.record.is_empty() and unparsed.confirmed == true, "an unparsable key is a confirmed empty: " + str(unparsed.reason))
	var no_host: Dictionary = ROSTER.for_spawn_lookup("lineagem_base508:npc:714:spawn:10861:territory:11561", "", false)
	check(no_host.record.is_empty() and no_host.confirmed == false, "no host map is not a confirmed empty")
	if SOURCE.not_installed():
		var unavailable: Dictionary = ROSTER.for_spawn_lookup("lineagem_base508:npc:714:spawn:10861:territory:11561", "m523_land_4", false)
		check(unavailable.record.is_empty() and unavailable.confirmed == false and unavailable.reason == "definitions_unavailable", "without the definitions the lookup is not a confirmed empty: " + str(unavailable.reason))

func _run() -> void:
	synthetic()
	var skipped: bool = SOURCE.not_installed()
	if not skipped: await with_pack()
	else: print("FIELD_POPULATION_SCOPE_PIN pack route SKIPPED: run with --source523-pack=<root>")
	print("FIELD_POPULATION_SCOPE_PIN_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence, "pack_route_skipped": skipped}))
	quit(0 if failures.is_empty() else 1)

func with_pack() -> void:
	root.size = Vector2i(1280, 720)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main entry"): world.queue_free(); return
	await QA.wait_for_aden_source(self, world)
	if not check(world.current523_aden_source_active() and int(world.orim_current_land().get("land_id", -1)) == 4, "starts on the original 아덴 field"):
		world.queue_free(); return
	var aden: Dictionary = world.orim_current_land()
	var first_keys: Array = world.field_population.record_kinds()
	first_keys.sort()
	var first_slots: int = world.field_population.slots.size()
	var population: Node = world.field_population
	for frame: int in 3000:
		if population._fold_queue.is_empty(): break
		await process_frame
	evidence["open_and_put_away"] = [population.records.size(), population._folded.size()]
	check(population._fold_queue.is_empty() and population._folded.size() > 1000, "아덴's far kinds are put away in play: %s" % str(evidence.open_and_put_away))
	var unequal: Array = []
	for index: int in range(0, population._folded.size(), 9):
		var kind: String = population._folded.keys()[index]
		if var_to_bytes(ROSTER.for_spawn_lookup(kind, str(population.field.data.map_id), bool(population._folded[kind][4])).record) != var_to_bytes(population.record_of(kind)): unequal.append(kind)
	check(unequal.is_empty(), "a record put away equals the roster's own: " + str(unequal.slice(0, 3)))
	var confirmed: Array = []
	for key: String in world.field_population._source_empty_rosters: confirmed.append(key)
	evidence["confirmed_empty"] = confirmed
	for key: String in confirmed:
		var parts: PackedStringArray = key.split("|")
		var looked: Dictionary = ROSTER.for_spawn_lookup(parts[0], parts[1], parts[2] == "true")
		check(looked.record.is_empty() and looked.confirmed == true, "a remembered empty is a confirmed one: %s %s" % [key, str(looked.reason)])
		evidence["confirmed_empty_reasons"] = evidence.get("confirmed_empty_reasons", []) + [str(looked.reason)]
	var missing_view: Dictionary = ROSTER.for_spawn_lookup("lineagem_base508:npc:714:spawn:999999999:territory:11561", "m523_land_4", false)
	check(missing_view.record.is_empty() and missing_view.confirmed == false, "a missing definition row is not a confirmed empty: " + str(missing_view.reason))
	world.level = 90
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["LandCondition", "CompetitionDungeonLand"]
	if "--aden-round-trip" in OS.get_cmdline_user_args():
		await return_bench(world,aden,waive)
		world.queue_free()
		await process_frame
		return
	for stop: Array in ROUTE:
		var land: int = -1
		var box: Array = stop[1]
		if stop[0] is String:
			var area: Dictionary = TRAVEL.destination(str(stop[0]))
			land = int(area.get("land_id", -1))
			box = area.get("bounds", [])
		else: land = int(stop[0])
		var moved: Dictionary = world.content523_enter_land(land, box, waive)
		check(moved.get("ok", false) and int(world.orim_current_land().get("land_id", -1)) == land, "travels to Land %d: %s" % [land, str(moved.get("reason", ""))])
		for frame: int in 10: await process_frame
	evidence["kept_after_route"] = world.field_population._source_records_by_scope.map(func(entry: Array) -> int: return int(entry[0].get("land_id", -1)))
	var cell: Array = aden.get("cell", [33441, 32813])
	# pop.roster rows of this frame, read before the logger can close it.
	var calls_before: int = int(HITCH._details.get("pop.roster", [0, 0, 0])[1])
	var back: Dictionary = world.content523_enter_land(4, [int(cell[0]) - 2, int(cell[1]) - 2, int(cell[0]) + 2, int(cell[1]) + 2], waive)
	var calls: int = int(HITCH._details.get("pop.roster", [0, 0, 0])[1]) - calls_before
	evidence["return_roster_calls"] = calls
	check(back.get("ok", false) and int(world.orim_current_land().get("land_id", -1)) == 4, "returns to 아덴: " + str(back.get("reason", "")))
	check(calls == 0, "the return to 아덴 after five other Lands builds no roster record: %d lookups" % calls)
	var keys: Array = world.field_population.record_kinds()
	keys.sort()
	check(keys == first_keys and world.field_population.slots.size() == first_slots, "the return populates the same records and slots as the first entry (%d slots)" % first_slots)
	world.queue_free()
	await process_frame

func _elapsed(name: String) -> int:
	return int(HITCH._details.get(name,[0])[0])

func return_bench(world: Node, aden: Dictionary, waive: Array) -> void:
	var original: Array=world.field_map.data.monster_spawn.duplicate(true)
	var towns: Array=world.field_map.data.npc_spawn.duplicate(true)
	var slots: int=world.field_population.slots.size()
	var controller: Object=world._aden_play_controller()
	var cell: Array=aden.get("cell",[33441,32813])
	var box: Array=[int(cell[0])-2,int(cell[1])-2,int(cell[0])+2,int(cell[1])+2]
	if not check(not original.is_empty() and not towns.is_empty() and slots>0,"verified original region and town inputs"):return
	HITCH.enabled=true
	for pass_id: int in 4:
		var old: Array=world.field_map.data.monster_spawn
		var old_towns: Array=world.field_map.data.npc_spawn
		var stop: Array=ROUTE[pass_id%3]
		var away: Dictionary=world.content523_enter_land(int(stop[0]),stop[1],waive)
		if not check(away.get("ok",false) and world.orim_current_land().get("land_id")==stop[0],"outbound "+str(stop[0])+" "+str(away.get("reason",""))):return
		for frame: int in 10:await process_frame
		# Mutations on detached fields must not seed the next visit.
		old[0].monster_types.append("test-detached")
		old_towns[0].source523_actions.append("test-detached")
		var monsters_before:=_elapsed("land.source_spawns")
		var town_before:=_elapsed("land.town_npcs")
		var pop_before:=_elapsed("land.population")
		var started:=Time.get_ticks_usec()
		var back: Dictionary=world.content523_enter_land(4,box,waive)
		var total:=Time.get_ticks_usec()-started
		if not check(back.get("ok",false) and world.orim_current_land().get("land_id")==4,"return "+str(back.get("reason",""))):return
		var regions: Variant=controller.get("_aden_regions")
		var inputs: Variant=controller.get("_aden_town")
		var returns:=int(regions.get("reuses",0)) if regions is Dictionary else 0
		var towns_used:=int(inputs.get("reuses",0)) if inputs is Dictionary else 0
		print("ADEN_RETURN ",JSON.stringify({"pass":pass_id,"total":total,"spawn":_elapsed("land.source_spawns")-monsters_before,"town":_elapsed("land.town_npcs")-town_before,"population":_elapsed("land.population")-pop_before,"reused":[returns,towns_used],"counts":[original.size(),towns.size(),slots]}))
		check(world.field_map.data.monster_spawn==original,"all regions and nested policy values equal")
		check(world.field_map.data.npc_spawn==towns,"all fresh NPC coordinates, actions and ordering equal")
		check(world.field_population.slots.size()==slots,"live slot count preserved")
		if pass_id==3 and "--require-aden-reuse" in OS.get_cmdline_user_args():
			check(returns>=3,"same verified Aden selection reused across visits")
		for frame: int in 10:await process_frame
