extends SceneTree
## First kill of a monster kind (phone 2026-12, build 91a5df6): kill.drop
## 543-597 ms, of which drop.candidates 440-591 ms (drop.membership 311-455,
## drop.host_bind ~125): the kind's original drop membership, every dropped
## item's ItemData and the host catalog indexes were built in the kill frame.
## Map entry now builds them under its loading screen
## (field_population._prewarm_kind_drops -> patch523_monster_drops.prewarm).
##
## Synthetic original rows (never 523 proof; same fixture injection as
## current523_npc_relation_index_test.gd) through the actual roll_detailed():
## - after prewarm, no kill builds a membership document;
## - every roll's loot and the RNG state after it equal the cold path, seed
##   for seed, and the kill's diagnostics are the same;
## - prewarm itself draws nothing and leaves diagnostics as they were;
## - the kill-frame drop.membership/host_bind time drops (relative check);
## - map-entry wiring: only under loading, the actor's own identity path.
##   godot --headless --path <repo> --script res://tests/drop_membership_prewarm_test.gd
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PATH := "user://drop-membership-prewarm-synthetic.zip"
const NPCS: Array[int] = [100, 101, 102]
const ITEMS: int = 60
const CATALOG_FILL: int = 4000
const SEEDS: int = 300
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DROP_MEMBERSHIP_PREWARM_FAIL ", label)

func _initialize() -> void: run.call_deferred()

func table(zip: ZIPPacker, meta: Array, name: String, rows: Array) -> void:
	zip.start_file("content/" + name + ".json")
	zip.write_file(("﻿" + JSON.stringify({"rows": rows})).to_utf8_buffer())
	zip.close_file()
	meta.append({"path": "content/" + name + ".json", "row_count": rows.size()})

func author(total: int = ITEMS) -> void:
	var zip := ZIPPacker.new()
	check(zip.open(PATH) == OK, "fixture authoring")
	var meta: Array = []
	var npcs: Array = []
	var desc: Array = []
	for npc: int in NPCS:
		npcs.append({"ID": npc, "Sprite": npc + 500, "DescId": npc, "Name": "npc%d" % npc, "TestNPC": false, "Category": 5})
		desc.append({"ID": npc, "Description": "몬스터%d" % npc})
	var items: Array = []
	var drops: Array = []
	var row_id: int = 1
	for i: int in range(1, total + 1):
		desc.append({"ID": 10000 + i, "Description": "물건%d" % i})
		items.append({"ID": i, "TestItem": i == 7, "CategoryID": 1, "GradeID": 1, "DescID": 10000 + i, "IdentifiedDescID": 10000 + i, "SpriteID": 0, "ServiceRegionCode": "", "Name": "item%d" % i})
	for n: int in NPCS.size():
		# Overlapping memberships, blessed/cursed variants, a quest row and a
		# duplicate row: the kinds of rows resolve() treats differently.
		for i: int in range(1, total + 1):
			if (i + n) % 3 == 0: continue
			drops.append({"ID": row_id, "NpcClassID": NPCS[n], "ItemClassID": i, "Bless": 1 + (i % 3 if i % 5 == 0 else 0), "RequiredQuestID": 99 if i == 11 else 0}); row_id += 1
			if i % 13 == 0:
				drops.append({"ID": row_id, "NpcClassID": NPCS[n], "ItemClassID": i, "Bless": 1, "RequiredQuestID": 0}); row_id += 1
	table(zip, meta, "NpcClass", npcs)
	table(zip, meta, "NpcCategory", [{"ID": 5, "IsAttackable": true, "IsShowDropInfo": true}])
	table(zip, meta, "DescData_Korean", desc)
	table(zip, meta, "NpcItemDropView", drops)
	table(zip, meta, "ItemClass", items)
	table(zip, meta, "ItemBlessCode", [{"ID": 1, "Name": "Normal"}, {"ID": 2, "Name": "Blessed"}, {"ID": 3, "Name": "Cursed"}])
	table(zip, meta, "ItemCategory", [{"ID": 1, "Name": "Weapon"}])
	table(zip, meta, "Grade", [{"ID": 1, "Name": "Normal"}])
	for extra: String in ["ItemEquipSlot", "ItemClassLimit", "QuestFreePass", "ItemBonus"]:
		table(zip, meta, extra, [{"ID": 1, "ItemClassID": 999999, "EquipSlotID": 1, "ClassID": 1, "BonusID": 1, "QuestID": 1}])
	zip.start_file("index.json")
	zip.write_file(JSON.stringify(meta).to_utf8_buffer())
	zip.close_file()
	zip.close()

func open_fixture() -> void:
	ROWS.reset()
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", PATH)
	ROWS._archive = ZIPReader.new()
	check(ROWS._archive.open(PATH) == OK, "fixture archive opens")
	ROWS._archive_path = PATH
	# Explicit fixture injection, no modification of the production SHA pin.
	ROWS._verified_sha = "synthetic-drop-membership-prewarm-only"
	ROWS._verified_bytes = FileAccess.open(PATH, FileAccess.READ).get_length()

## A fresh session: every drop-owner cache empty (as after boot).
func cold_caches() -> void:
	DROPS._current_reference_data.clear(); DROPS._current_documents.clear(); DROPS._current_resolved.clear()
	DROPS._current_drop_positions.clear(); DROPS._definition_ids.clear(); DROPS._definition_lru.clear()
	DROPS._current_source_identity = {}; DROPS._indexes.clear(); DROPS._index_catalog = {}; DROPS._index_catalog_size = -1
	DROPS._sources.clear(); DROPS.diagnostics = {}
	open_fixture()

func catalog(total: int = ITEMS) -> Dictionary:
	var by_name: Dictionary = {}
	var grades: Array = LOOT.EQUIPMENT_GRADES
	for i: int in range(1, total + 1):
		var id := str(i)
		var slot: String = ["weapon", "material", "consumable", "armor"][i % 4]
		by_name["물건" + id] = {"name": "물건" + id, "source": "inven", "sourceId": id, "sourceUrl": "https://lineagem.inven.co.kr/db/item/" + id,
			"slot": slot, "type": slot, "grade": grades[i % grades.size()], "heal": 10 if slot == "consumable" else 0}
	# The rest of a host catalog (the whole of it is indexed once).
	for i: int in CATALOG_FILL:
		by_name["채움%d" % i] = {"name": "채움%d" % i, "source": "inven", "sourceId": str(100000 + i), "sourceUrl": "", "slot": "material", "type": "material", "grade": "일반"}
	return {"patch523_by_name": by_name, "by_name": {}}

func identity(npc: int) -> Dictionary:
	return {"kind": DROPS.KIND, "source_npc_id": npc, "source_sprite_id": npc + 500, "source_name": "npc%d" % npc,
		"current_source_admitted": true, "source_desc_id": npc, "source_input_identity": ROWS.identity()}

func stage_usec(stage: String) -> int:
	return int((HITCH._details.get(stage, [0, 0, 0]) as Array)[0])

## Rolls kept for kinds the bounded document cache has let go are never answered
## from again, so they must not hold the whole membership either.
func rolls_let_go(cat: Dictionary) -> void:
	cold_caches()
	DROPS._roll_memo.clear()
	var rolls: Script = load("res://scripts/loot/reward_row_drops523.gd")
	var first: PackedByteArray = var_to_bytes(rolls.candidates_for_roll(identity(NPCS[0]), cat))
	rolls.candidates_for_roll(identity(NPCS[1]), cat)
	# Other fields' kinds fill the cache up to its limit.
	for number: int in DROPS.DOCUMENT_CACHE_LIMIT - 2: DROPS._current_documents["other%d" % number] = {}
	check(DROPS._roll_memo.size() == 2 and DROPS.membership_cached(NPCS[0]), "two kinds' rolls are kept")
	rolls.candidates_for_roll(identity(NPCS[2]), cat)
	check(not DROPS.membership_cached(NPCS[0]) and DROPS.membership_cached(NPCS[1]), "the next field's kind pushes the oldest membership out")
	var held: Array = DROPS._roll_memo.values().map(func(entry: Dictionary) -> String: return entry.document.npcs.keys()[0])
	held.sort()
	evidence["rolls_held"] = held
	check(held == [str(NPCS[1]), str(NPCS[2])], "only resident memberships' rolls are kept: %s" % str(held))
	check(not first.is_empty() and var_to_bytes(rolls.candidates_for_roll(identity(NPCS[0]), cat)) == first, "the kind let go reads the same candidates again")

## Kills of every kind: [loot, RNG state, diagnostics] per roll, plus the
## first kill's membership+host_bind time per kind and documents built.
func kills(cat: Dictionary) -> Dictionary:
	var results: Array = []
	var first_usec: Array = []
	var builds_before: int = DROPS.membership_builds
	var rng := RandomNumberGenerator.new()
	for npc: int in NPCS:
		var value: Dictionary = identity(npc)
		for seed_value: int in SEEDS:
			rng.seed = seed_value * 7919 + npc
			HITCH._details.clear()
			# Boss rolls always pick (several equipment rolls) and so resolve.
			var loot: Array[Dictionary] = LOOT.roll_detailed([], seed_value % 2 == 0, cat, rng, "", value)
			if seed_value == 0: first_usec.append(stage_usec("drop.membership") + stage_usec("drop.host_bind"))
			for entry: Dictionary in loot:
				var proof: Variant = entry.get("source_m_drop_proof")
				if proof is Dictionary: check(not proof.is_empty(), "proof present")
			results.append([var_to_bytes(loot), rng.state, var_to_bytes(DROPS.diagnostics)])
	return {"results": results, "first_usec": first_usec, "builds": DROPS.membership_builds - builds_before}

func run() -> void:
	author()
	HITCH.enabled = true
	var cat: Dictionary = catalog()

	# Cold: every kind's first kill builds its membership (as on the phone).
	cold_caches()
	var cold: Dictionary = kills(cat)
	check(int(cold.builds) == NPCS.size(), "cold: each kind's first kill builds its membership (%d)" % int(cold.builds))
	var non_empty: int = 0
	for row: Array in cold.results:
		if (bytes_to_var(row[0]) as Array).size() > 0: non_empty += 1
	check(non_empty > SEEDS / 4, "fixture produces loot (%d rolls with drops)" % non_empty)

	# Warm: map entry (loading) prewarms the kinds, then the same kills.
	cold_caches()
	var builds: int = DROPS.membership_builds
	DROPS.diagnostics = {"marker": "kept"}
	var rng_probe := RandomNumberGenerator.new()
	rng_probe.seed = 42
	var probe_state: int = rng_probe.state
	var started: int = Time.get_ticks_usec()
	for npc: int in NPCS:
		var groups: Dictionary = DROPS.prewarm(identity(npc), cat)
		check(not groups.is_empty(), "prewarm resolves kind %d" % npc)
		check(DROPS.membership_cached(npc), "prewarm retains kind %d" % npc)
	evidence["prewarm_usec"] = Time.get_ticks_usec() - started
	check(DROPS.membership_builds - builds == NPCS.size(), "prewarm builds each kind once")
	check(DROPS.diagnostics == {"marker": "kept"}, "prewarm leaves the kill diagnostics as they were")
	check(rng_probe.state == probe_state, "prewarm draws nothing")
	check(DROPS.prewarm({"kind": DROPS.KIND, "source_npc_id": 100, "current_source_admitted": false}, cat).is_empty(), "an unadmitted identity is not warmed")
	var warm: Dictionary = kills(cat)
	check(int(warm.builds) == 0, "no kill rebuilds a prewarmed membership (%d)" % int(warm.builds))
	check(warm.results.size() == cold.results.size(), "same number of rolls")
	var mismatches: int = 0
	for index: int in mini(warm.results.size(), cold.results.size()):
		if warm.results[index] != cold.results[index]: mismatches += 1
	check(mismatches == 0, "loot, RNG state and diagnostics equal the cold path for every roll (%d differ)" % mismatches)
	var cold_first: int = 0
	var warm_first: int = 0
	for value: int in cold.first_usec: cold_first += value
	for value: int in warm.first_usec: warm_first += value
	evidence["cold_first_kill_membership_host_bind_usec"] = cold_first
	evidence["warm_first_kill_membership_host_bind_usec"] = warm_first
	check(warm_first * 3 < cold_first, "first-kill membership+host_bind at least 3x cheaper after prewarm: %d -> %d us" % [cold_first, warm_first])

	# A kind beyond the bounded cache is rebuilt identically on its kill.
	cold_caches()
	for npc: int in NPCS: DROPS.prewarm(identity(npc), cat)
	DROPS._current_documents.erase(str(NPCS[0]))
	builds = DROPS.membership_builds
	var evicted: Dictionary = kills(cat)
	check(int(evicted.builds) == 1 and evicted.results == cold.results, "an evicted kind rebuilds once with the same results")

	rolls_let_go(cat)
	walked_in(cat, cold)

	# Map-entry wiring.
	var source: String = FileAccess.get_file_as_string("res://scripts/maps/field_population.gd")
	var at: int = source.find("func _preadmit_active_kinds(")
	var body: String = source.substr(at, source.find("\nfunc ", at + 10) - at)
	check(body.contains("if budget_usec < 0:") and body.contains("_prewarm_kind_drops(drop_kinds, catalog, at)"), "drop memberships are warmed only under a loading screen (no in-play budget)")
	check(body.contains("var projected: Variant = catalog.project_actor_record(base508.npc_record(int(bound.source_m_npc_id), bound))") and body.contains("_preadmit_records[str(name_value)] = projected"), "the actor's own projected record is the warm-up input")
	var warm_at: int = source.find("func _prewarm_kind_drops(")
	var warm_body: String = source.substr(warm_at, source.find("\nfunc ", warm_at + 10) - warm_at)
	check(warm_body.contains("PATCH523_DROPS.identity(kind.record, catalog)") and warm_body.contains("world.get(\"loot_catalog\")") and warm_body.contains("PATCH523_DROPS.prewarm(identity, loot_catalog)"), "monster.gd's identity path and the world's loot catalog")
	check(warm_body.contains("DROP_PREWARM_LOADING_USEC") and warm_body.contains("PATCH523_DROPS.DOCUMENT_CACHE_LIMIT"), "bounded by a loading budget and the membership cache size")
	check(not (warm_body + body).contains("rng") and not warm_body.contains("_spawn_slot"), "no RNG or spawn in the warm-up")
	var spawn_at: int = source.find("func _spawn_slot_measured(")
	var spawn_body: String = source.substr(spawn_at, source.find("\nfunc ", spawn_at + 10) - spawn_at)
	check(spawn_body.find("_queue_spawned_drop(monster.loot_source_identity)") > spawn_body.find("PATCH523_DROPS.substitute_identity(monster.loot_source_identity"), "a spawned actor queues its own final drop identity")
	check(source.contains("FRAME_HITCH.detail(\"drop.prewarm_entry\"") and source.contains("FRAME_HITCH.detail(\"drop.prewarm_ground\""), "recorded for the phone performance log")

	OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	ROWS.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await benchmark()
	print("DROP_MEMBERSHIP_PREWARM_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "synthetic_only": evidence}))
	quit(0 if failures.is_empty() else 1)

class CatalogOwner extends Node:
	var loot_catalog: Dictionary = {}

## A town entry prepares no kind; the player then walks into a field. The kinds
## that start to live there are read in idle frames before their first kill.
func walked_in(cat: Dictionary, cold: Dictionary) -> void:
	cold_caches()
	var pop := FieldPopulation.new()
	var owner := CatalogOwner.new()
	owner.loot_catalog = cat
	pop.world = owner
	var town: Array[Dictionary] = []
	pop._prewarm_kind_drops(town, null, Vector2.ZERO)
	check(DROPS._current_documents.is_empty() and not pop.idle_prewarm_pending(), "a town entry reads no kind")
	check(not DROPS._indexes.is_empty(), "the shared catalog index is built at the town entry")
	for npc: int in NPCS:
		var carried: Dictionary = identity(npc)
		var original: Dictionary = carried.duplicate(true)
		pop._queue_spawned_drop(carried)
		pop._queue_spawned_drop(carried)
		check(carried == original and not is_same(pop._idle_drop_queue.back().identity, carried), "the actor's identity is left alone")
	check(pop._idle_drop_queue.size() == NPCS.size(), "each kind that starts to live is queued once (%d)" % pop._idle_drop_queue.size())
	pop._queue_spawned_drop({})
	pop._queue_spawned_drop({"kind": DROPS.KIND, "source_npc_id": 999, "current_source_admitted": false})
	check(pop._idle_drop_queue.size() == NPCS.size(), "an actor without an admitted original row is not queued")
	var steps: int = 0
	while not pop._idle_drop_queue.is_empty() and steps < 10000:
		pop._idle_prewarm_step()
		steps += 1
	check(steps > NPCS.size() and NPCS.all(func(npc: int) -> bool: return DROPS.membership_cached(npc)), "read over several idle steps (%d)" % steps)
	var walked: Dictionary = kills(cat)
	check(int(walked.builds) == 0, "no first kill builds a membership (%d)" % int(walked.builds))
	check(walked.results == cold.results, "loot, RNG state and diagnostics equal the unprepared path")
	pop._queue_spawned_drop(identity(NPCS[0]))
	check(pop._idle_drop_queue.is_empty(), "a later spawn of a known kind asks for nothing")
	pop.free()
	owner.free()

const QA = preload("res://tests/qa_class_selection.gd")

# The 8f1d874b loop for a same-process, same-input comparison. Only the
# decision about idle work differs. The actual owner, Main and deaths are shared.
class Before extends FieldPopulation:
	func _idle_prewarm_step() -> void:
		var started: int = FRAME_HITCH.now()
		var units: int = 0
		while idle_prewarm_pending() and (units == 0 or FRAME_HITCH.now() - started < IDLE_PREWARM_FRAME_USEC):
			units += 1
			if not _idle_drop_queue.is_empty(): _idle_drop_unit(maxi(500, IDLE_PREWARM_FRAME_USEC - (FRAME_HITCH.now() - started)))
			else: _idle_ground_unit()
		FRAME_HITCH.detail("drop.idle_prewarm", started)

	func _idle_drop_unit(budget_usec: int = IDLE_PREWARM_FRAME_USEC) -> void:
		var entry: Dictionary = _idle_drop_queue[0]
		var npc_id: int = int(entry.identity.source_npc_id)
		if PATCH523_DROPS.membership_cached(npc_id):
			_idle_drop_queue.pop_front()
			return
		if entry.items == null:
			entry.items = PATCH523_DROPS.drop_item_ids(npc_id)
			return
		var items: Array = entry.items
		if int(entry.index) < items.size():
			# A crafting book's GachaCraft graph (~8 MB) is built and walked over
			# several units (warm_item_step) before its entry is read.
			if not PATCH523_DROPS.warm_item_step(int(items[int(entry.index)]), budget_usec): return
			entry.index = int(entry.index) + 1
			FRAME_HITCH.count("drop.idle_items")
			return
		_idle_drop_queue.pop_front()
		var loot_catalog: Variant = world.get("loot_catalog") if world != null else null
		if not loot_catalog is Dictionary: return
		var groups: Dictionary = PATCH523_DROPS.prewarm(entry.identity, loot_catalog)
		if PATCH523_DROPS.membership_cached(npc_id): FRAME_HITCH.count("drop.idle_warmed")
		for group: Variant in groups.values():
			if group is Dictionary and not group.get("retired_label", false): _queue_idle_ground(int(group.get("item_class_id", -1)))

func distribution(samples: Array) -> Dictionary:
	var times := samples.duplicate()
	times.sort()
	return {"n":times.size(),"us":times.reduce(func(sum: int, v: int) -> int: return sum + v,0),
		"p95":times[ceili(times.size() * 0.95)-1],"max":times.back(),
		"over16":times.filter(func(us: int) -> bool: return us>16000).size(),
		"over50":times.filter(func(us: int) -> bool: return us>50000).size()}

const PriorFloor = preload("res://tests/support/burst_ground_reference.gd")

func play(w: TwilightWorld, after: bool, reference: bool = false) -> Array:
	w.ground_loot = PriorFloor.new() if reference else TwilightGroundLootManager.new()
	w.ground_loot.configure(w)
	w.ground_loot.activate("m523_land_4")
	cold_caches()
	DROPS._roll_memo.clear()
	HITCH.enabled = true
	HITCH._counters.clear()
	var pop: FieldPopulation = FieldPopulation.new() if after else Before.new()
	pop.world = w
	w.loot_catalog = catalog(120)
	w.rng.seed = 761
	w._hunt_diamond_rng.seed = 123
	var initial := [w.rng.state, w._hunt_diamond_rng.state]
	for npc: int in NPCS:
		var value := identity(npc)
		if after:
			check(pop.IDLE_DROPS.append_kind(pop._idle_drop_queue,value),"first enqueue")
			check(not pop.IDLE_DROPS.append_kind(pop._idle_drop_queue,value),"deduplicate kind")
		else:
			pop._idle_drop_queue.append({"identity":value, "items":null, "index":0})
	var idle: Array = []
	var idle_wall: Array = []
	var reuse := 0
	var wide := 0
	var original := DROPS.membership_builds
	while pop.idle_prewarm_pending() and idle.size() < 10000:
		# FrameHitchLog publishes and clears these counters at frame end.
		var reuse_start := int(HITCH._counters.get("drop.idle_reused",0))
		var wide_start := int(HITCH._counters.get("drop.idle_wide",0))
		var started := Time.get_ticks_usec()
		pop._idle_prewarm_step()
		idle.append(Time.get_ticks_usec()-started)
		reuse += int(HITCH._counters.get("drop.idle_reused",0)) - reuse_start
		wide += int(HITCH._counters.get("drop.idle_wide",0)) - wide_start
		await process_frame
		idle_wall.append(Time.get_ticks_usec()-started)
		check(DROPS._definition_lru.size() <= DROPS.DEFINITION_CACHE_LIMIT, "bounded between slices")
	check(not pop.idle_prewarm_pending() and DROPS.membership_builds-original == 3, "all three memberships")
	check([w.rng.state,w._hunt_diamond_rng.state] == initial and DROPS.diagnostics.is_empty(), "no RNG or diagnostic side effect")
	if after: check(reuse > 0 and wide == 3,"overlapping wide reads staged: %d reuse, %d wide"%[reuse,wide])
	var result: Array = []
	var report := {"after":after,"reference":reference, "idle":distribution(idle),"idle_frame":distribution(idle_wall), "reused":reuse, "wide":wide}
	var actor_count := 0
	var diamond_kills := 0
	var kinds := ["first","repeat","burst"]
	for phase: String in kinds:
		var frames: Array = []
		var intervals: Array = []
		var count := 0
		var stages: Dictionary = {}
		var slowest: Dictionary = {}
		var floor_rows := 0
		for frame: int in (3 if phase == "first" else 20):
			var actors: Array[TwilightMonster] = []
			for index: int in (4 if phase == "burst" else 1):
				var actor: TwilightMonster = w.MONSTER_SCENE.instantiate()
				w.monsters_root.add_child(actor)
				check(actor.setup({"name":"drop_probe","hp":10,"atk":1,"lv":1,"xp":1,"gold":10,"is_boss":true},w.player,w,null),"spawn")
				actor.set_physics_process(false)
				actor.global_position = w.player.global_position + Vector2(5,0)
				actor.loot_source_identity = identity(NPCS[actor_count % 3])
				if not actor.died.is_connected(w._on_monster_died): actor.died.connect(w._on_monster_died)
				actors.append(actor)
				actor_count += 1
				count += 1
			var gold := w.gold
			var xp := w.experience
			HITCH._details.clear()
			var started := Time.get_ticks_usec()
			for actor: TwilightMonster in actors: actor.take_damage(9999)
			var elapsed := Time.get_ticks_usec()-started
			frames.append(elapsed)
			check(w.ground_loot.records.size()==w.ground_loot.views.size() and not w.ground_loot.records.is_empty(),"all buttons mounted in kill frame")
			var current := {"damage":elapsed}
			for key: String in HITCH._details:
				if key.begins_with("kill.") or key.begins_with("drop.") or key.begins_with("save."):
					current[key] = int(HITCH._details[key][0])
			for key: String in current: stages[key] = int(stages.get(key,0)) + int(current[key])
			if elapsed > int(slowest.get("damage",-1)): slowest = current
			await process_frame
			intervals.append(Time.get_ticks_usec()-started)
			var rewards: Array = []
			for drop: Dictionary in w.ground_loot.records.values():
				var button: TwilightGroundLoot = w.ground_loot.views[drop.id]
				rewards.append([drop.item_name,drop.quantity,drop.get("item_record",{}).get("source_m_drop_proof",{}),drop.position,button.name_lift,button.get_meta("source_display_name",""),button.body_drawn()])
			floor_rows += rewards.size()
			result.append([w.rng.state,w._hunt_diamond_rng.state,var_to_bytes(rewards),w.gold-gold,w.experience-xp])
			check(w.ground_loot.views.size() == rewards.size() and not rewards.is_empty(),"live floor buttons for rewards")
			if phase == "first":
				# Half of the kills leave 다이아: the ones that do pay once.
				var paid := not w.ground_loot.records.values().any(TwilightGroundLootManager.hunt_diamond)
				if not paid: diamond_kills += 1
				for id: String in w.ground_loot.records.keys():
					var record: Dictionary = w.ground_loot.records[id]
					if not TwilightGroundLootManager.hunt_diamond(record): continue
					var view: Button = w.ground_loot.views[id]
					view.set("visible_since",Time.get_ticks_msec()-1000)
					var origin := w.player.global_position
					w.player.global_position = Vector2(record.position[0],record.position[1])
					var prior := int(w.inventory.get(record.item_name,0))
					paid = w._collect_ground_drop(view) and not w._collect_ground_drop(view) and w.inventory[record.item_name] == prior+record.quantity
					w.player.global_position = origin
					break
				check(paid, "floor diamond pickup credits once")
			w._clear_drops()
			for actor: TwilightMonster in actors: actor.queue_free()
		print("DROP_IDLE_BENCH ",JSON.stringify({"after":after,"reference":reference,"phase":phase,"rows":floor_rows,"total":stages,"slowest":slowest}))
		report[phase] = distribution(frames)
		report[phase+"_frame"] = distribution(intervals)
		report[phase]["kills"] = count
	check(DROPS.membership_builds-original == 3,"no kill rebuilt a membership")
	check(diamond_kills > 0, "a first kill leaves 다이아")
	print("DROP_IDLE_BENCH ", JSON.stringify(report))
	pop.free()
	return result

func benchmark() -> void:
	var w: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(w)
	check(QA.enter_game(w),"enter real Main")
	# With the original pack Main opens the 523 field deferred after entry; a
	# fixture field swapped in first made that open fail and print
	# CURRENT523_SESSION_OPEN_FAILED ("복귀할 지도와 캐릭터를 확인하지 못했습니다",
	# which the core runner counts as a failure). Let it finish, then close the
	# session so the fixture is the only field, as ai_users_test does.
	await QA.wait_for_aden_source(self, w)
	if w.current523_aden_play_active: w.close_current523_aden_play(false)
	w.set_process(false)
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	w.player.set_auto_enabled(false)
	w.save_timer = -100000
	w._clear_monsters()
	w._clear_drops()
	w.field_map = null
	w.monster_db = [] # prevent unrelated replacement draws between frames
	w.process_mode = Node.PROCESS_MODE_DISABLED # synchronous deaths only, no background combat
	w.astar = AStarGrid2D.new()
	w.astar.region = Rect2i(0,0,16,16)
	w.astar.cell_size = Vector2.ONE * w.tile_size
	w.astar.update()
	w.player.global_position = w._cell_to_world(Vector2i(7,7))
	w.ground_loot.activate("m523_land_4")
	w.level = 50
	w.experience = 0
	w.exp_need = 10000000
	author(120)
	var initial_ain := w.ain_service.export_state().duplicate(true)
	var before := await play(w,false,true)
	w.ain_service.import_state(initial_ain.duplicate(true))
	var prior := await play(w,true,true)
	w.ain_service.import_state(initial_ain.duplicate(true))
	var after := await play(w,true)
	check(prior == after,"bd59e5ec placement, visual binding, rewards, experience, adena and RNG parity")
	check(before == after and after.size() == 43, "all kill groups: floor rewards and both RNG states unchanged")
	var total := 0
	var proven := 0
	var diamonds := 0
	for row: Array in after:
		var items: Array = bytes_to_var(row[2])
		total += items.size()
		for item: Array in items:
			if not item[2].is_empty(): proven += 1
			elif item[0] == "다이아": diamonds += 1
	check(proven > 0, "compared actual source drop proofs")
	# 103 paid kills, half of them with 다이아.
	check(diamonds > 30 and diamonds < 75 and total > diamonds, "actual floor loot beyond %d diamond drops: %d"%[diamonds,total])
	w.queue_free()
	OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	ROWS.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await process_frame
