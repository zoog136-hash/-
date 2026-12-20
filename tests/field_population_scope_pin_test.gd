extends SceneTree
## The start field's (Land 4, 아덴) roster records stay kept while other Lands
## use the three-scope limit (phone 523.1380: after three other Lands the
## return to 아덴 rebuilt 1,355 records, pop.roster 0.89 s of a 2.0 s entry).
## Synthetic (always): the kept list with Land 4 first and five later Lands.
## With --source523-pack=<root>, actual Main travels 아덴 -> five other Lands
## -> 아덴 (five other Lands). Every valid roster record returns as the same
## Dictionary; the only for_spawn calls allowed are exact still-empty tuples.
const POP = preload("res://scripts/maps/field_population.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
## Known landings: the village (입장 텔레포트), 오만의 탑 1층 (1층 포털 도착 좌표),
## 2층 (the 2층 scroll's Locations cell), 기란 감옥 and 수련 던전 (지역 이동 853, 873).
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
	strict_contract()

func region_tuples(field: PlayableField) -> Array:
	var tuples: Array = []
	for region: Dictionary in field.data.get("monster_spawn", []):
		if region.has("source_m_key"):
			tuples.append([str(region.source_m_key), str(field.data.map_id), bool(region.get("source_m_allow_contextual", false)), region.get("monster_types", []).duplicate(true)])
	# Preserve repeated regions: each occurrence is a configure() query, even
	# when two authored regions have the same tuple.
	tuples.sort_custom(func(a: Array, b: Array) -> bool: return JSON.stringify(a) < JSON.stringify(b))
	return tuples

func source_records(records: Dictionary, tuples: Array) -> Dictionary:
	var keys: Dictionary = {}
	for tuple: Array in tuples: keys[str(tuple[0])] = true
	var refs: Dictionary = {}
	for key: String in records:
		var record: Variant = records[key]
		if keys.has(key) or (record is Dictionary and record.has("source_m_catalog_key")):
			refs[key] = record # Intentionally shallow: == alone cannot prove reuse.
	return refs

func bindings(refs: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in refs:
		var record: Dictionary = refs[key]
		result[key] = [record.get("source_m_current523_final"), record.get("source_m_catalog_key"), record.get("source_m_runtime_host_map"), record.get("source_m_allow_contextual")]
	return result

func snapshot(population: Node) -> Dictionary:
	var tuples: Array = region_tuples(population.field)
	var refs: Dictionary = source_records(population.records, tuples)
	return {"scope":population._source_record_scope_for(population.field).duplicate(true), "tuples":tuples, "records":refs, "bindings":bindings(refs)}

func matches(record: Dictionary, tuple: Array) -> bool:
	return record.get("source_m_current523_final") == true and record.get("source_m_catalog_key") == tuple[0] \
		and record.get("source_m_runtime_host_map") == tuple[1] and record.get("source_m_allow_contextual") == tuple[2]

func reuse_problems(first: Dictionary, scope_now: Dictionary, refs: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	if scope_now != first.scope: problems.append("complete source scope changed")
	var before_keys: Array = first.records.keys(); before_keys.sort()
	var after_keys: Array = refs.keys(); after_keys.sort()
	if before_keys != after_keys: problems.append("source record key set changed")
	if bindings(refs) != first.bindings: problems.append("cached binding flags changed")
	for key: String in first.records:
		if not refs.has(key) or not is_same(first.records[key], refs[key]): problems.append("record was replaced: " + key)
	var matched: Dictionary = {}
	for tuple: Array in first.tuples:
		var key: String = str(tuple[0])
		if not refs.has(key): continue
		if not matches(refs[key], tuple) or tuple[3] != [key]: problems.append("cached record does not fit its exact region: " + key)
		else: matched[key] = true
	for key: String in refs:
		if not matched.has(key): problems.append("cached source record has no matching region: " + key)
	return problems

func empty_requeries(tuples: Array, refs: Dictionary, provider: Callable) -> Dictionary:
	var empty: Array = []
	var problems: Array[String] = []
	for tuple: Array in tuples:
		var key: String = str(tuple[0])
		if matches(refs.get(key, {}), tuple):
			if tuple[3] != [key]: problems.append("valid cached result would be discarded: " + key)
			continue
		var queried: Dictionary = provider.call(key, str(tuple[1]), "", bool(tuple[2]))
		if not queried.is_empty(): problems.append("uncached tuple resolves to a nonempty record: " + JSON.stringify(tuple))
		else: empty.append(tuple.duplicate(true))
	return {"empty":empty, "problems":problems}

func exact_query_count(calls: int, queries: Dictionary) -> bool:
	return queries.problems.is_empty() and calls == queries.empty.size()

func strict_contract() -> void:
	var map: String = "m523_land_4"
	var record: Dictionary = {"source_m_current523_final":true,"source_m_catalog_key":"kept","source_m_runtime_host_map":map,"source_m_allow_contextual":false}
	var tuples: Array = [["kept",map,false,["kept"]],["empty",map,false,["empty"]],["empty",map,false,["empty"]]]
	var refs: Dictionary = {"kept":record}
	var first: Dictionary = {"scope":scope(4),"records":refs.duplicate(),"bindings":bindings(refs),"tuples":tuples}
	check(reuse_problems(first, scope(4), refs).is_empty(), "strict reuse accepts the same bound Dictionary")
	check(not reuse_problems(first, scope(4), {"kept":record.duplicate(true)}).is_empty(), "equal contents in a new Dictionary do not prove reuse")
	record.source_m_allow_contextual = true
	check(not reuse_problems(first, scope(4), refs).is_empty(), "an in-place contextual flag change is rejected")
	record.source_m_allow_contextual = false
	var discarded: Dictionary = first.duplicate(); discarded.tuples = [["kept",map,false,["different"]]]
	check(not reuse_problems(discarded, scope(4), refs).is_empty(), "a nonempty record discarded by monster_types is rejected")
	var seen: Array = []
	var empty: Dictionary = empty_requeries(tuples, refs, func(key: String, host: String, _path: String, contextual: bool) -> Dictionary:
		seen.append([key,host,contextual]); return {})
	check(seen == [["empty",map,false],["empty",map,false]] and exact_query_count(2, empty), "only actually empty tuples requery, with every repeated region counted")
	check(not exact_query_count(1, empty) and not exact_query_count(3, empty), "missing and surplus observed calls are both rejected")
	var changed: Dictionary = empty_requeries(tuples, refs, func(_key: String, _host: String, _path: String, _contextual: bool) -> Dictionary: return record.duplicate(true))
	check(not exact_query_count(2, changed), "a formerly missing tuple returning a new record is never allowed as an empty retry")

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
	var first: Dictionary = snapshot(world.field_population)
	evidence["initial_scope"] = first.scope
	evidence["initial_records"] = first.records.size()
	evidence["initial_regions"] = first.tuples.size()
	check(not first.scope.is_empty() and not first.records.is_empty() and not first.tuples.is_empty(), "original Aden has a nonempty scoped source roster")
	check(reuse_problems(first, first.scope, first.records).is_empty(), "initial records match their complete source tuples")
	var initial_queries: Dictionary = empty_requeries(first.tuples, first.records, ROSTER.for_spawn)
	check(initial_queries.problems.is_empty(), "initial uncached tuples really have no roster record: " + str(initial_queries.problems))
	evidence["initial_empty_tuples"] = initial_queries.empty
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
	# The reserve stores scope+records, not a region array. Validate those
	# records against the first field's tuple manifest; compare the actual
	# complete region arrays when the returned field exists below.
	var pinned: Array = []
	for entry: Array in world.field_population._source_records_by_scope:
		if int(entry[0].get("land_id", -1)) == 4: pinned.append(entry)
	if not check(pinned.size() == 1, "exactly one original Aden scope remains pinned"):
		world.queue_free(); await process_frame; return
	var kept: Dictionary = source_records(pinned[0][1], first.tuples)
	var pin_problems: Array[String] = reuse_problems(first, pinned[0][0], kept)
	check(pin_problems.is_empty(), "five Lands preserve every Aden source record and binding: " + str(pin_problems))
	var before_queries: Dictionary = empty_requeries(first.tuples, kept, ROSTER.for_spawn)
	check(before_queries.problems.is_empty() and before_queries.empty == initial_queries.empty, "the same exact unresolved tuples remain empty before return: " + str(before_queries))
	var cell: Array = aden.get("cell", [33441, 32813])
	check(HITCH.enabled, "synchronous roster call instrumentation is enabled")
	var before_roster: Array = HITCH._details.get("pop.roster", [0,0,0]).duplicate()
	var frame: int = Engine.get_process_frames()
	var closed_frame: int = HITCH._last_frame
	var back: Dictionary = world.content523_enter_land(4, [int(cell[0]) - 2, int(cell[1]) - 2, int(cell[0]) + 2, int(cell[1]) + 2], waive)
	# No await: neither a frame close nor the heartbeat may consume/mix this
	# delta. take_window() alone would leave current-frame _details pending.
	var after_roster: Array = HITCH._details.get("pop.roster", [0,0,0]).duplicate()
	var roster: Array = [int(after_roster[0])-int(before_roster[0]), int(after_roster[1])-int(before_roster[1])]
	evidence["return_roster"] = roster
	evidence["pending_before_return"] = before_roster
	check(Engine.get_process_frames() == frame and HITCH._last_frame == closed_frame and int(roster[1]) >= 0, "roster delta covers only the synchronous return without a frame close")
	check(back.get("ok", false) and int(world.orim_current_land().get("land_id", -1)) == 4, "returns to 아덴: " + str(back.get("reason", "")))
	var returned: Dictionary = snapshot(world.field_population)
	var return_problems: Array[String] = reuse_problems(first, returned.scope, returned.records)
	check(return_problems.is_empty(), "return reuses every valid original Dictionary and its binding: " + str(return_problems))
	check(returned.tuples == first.tuples, "return has the same complete source region tuple multiset")
	var queries: Dictionary = empty_requeries(returned.tuples, kept, ROSTER.for_spawn)
	evidence["return_empty_tuples"] = queries.empty
	evidence["return_records"] = returned.records.size()
	check(queries.problems.is_empty() and queries.empty == initial_queries.empty, "every return cache miss still resolves to an actually empty tuple: " + str(queries))
	check(exact_query_count(int(roster[1]), queries), "return calls equal exactly the still-empty region occurrences: %s / %d" % [str(roster), queries.empty.size()])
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
