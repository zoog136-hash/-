extends SceneTree
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const AWAKENING_SUPPLY = preload("res://scripts/cards/native_awakening_supply.gd")
const HUNT_ADENA = preload("res://scripts/loot/hunt_adena523.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
var failures: Array[String] = []
var checks: int = 0
var evidence: Dictionary = {}
var admitted_records: Array[Dictionary] = []
var group_lookup: Dictionary = {}

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("PATCH523_DROP_FAIL: ", label)

func item(id: String, slot: String, grade: String = "일반") -> Dictionary:
	return {"name":"fixture"+id, "source":"inven", "sourceId":id, "sourceUrl":"https://lineagem.inven.co.kr/db/item/"+id, "slot":slot, "type":slot, "grade":grade, "heal":10 if id == "2" else 0}

func fixtures() -> Dictionary:
	var gear: Dictionary = item("1", "weapon", "희귀")
	var potion: Dictionary = item("2", "consumable", "유일")
	var material: Dictionary = item("3", "material")
	var rows: Array = []
	for values: Array in [[1,1,1,0],[2,1,1,0],[3,1,2,0],[4,1,1,99],[5,2,1,0],[6,2,2,0],[7,3,1,0],[8,1,14,0],[9,4,1,0]]:
		rows.append({"ID":values[0], "NpcClassID":100, "ItemClassID":values[1], "Bless":values[2], "RequiredQuestID":values[3], "source_row_1based":values[0]})
	return {"document":{"npcs":{"100":{"sprite_id":70,"source_name":"fixture-npc","attackable":true,"test_npc":false,"show_drop_info":true,"display_name":"fixture"}}, "drops":{"100":rows}, "bindings":{"1":gear,"2":potion,"3":material}, "bless_codes":{"1":"normal","2":"blessed","3":"cursed"}}, "catalog":{"by_name":{gear.name:gear,potion.name:potion,material.name:material}}, "identity":{"kind":DROPS.KIND,"source_npc_id":100,"source_sprite_id":70,"source_name":"fixture-npc"}}

func source_condition_checks() -> void:
	var first := {"excluded": true}
	var missing := {"reason": "source_row_missing_or_ambiguous", "id": 16}
	var unresolved := {"blockers": [null, "source_spell_unavailable", "already_active"], "unresolved": [missing]}
	var item := {"ID": 195371}
	var broken := {"item_class": item, "graph": [first, "literal", {7: unresolved}], "ok": false}
	var admission: Dictionary = DROPS._current_host_condition_admission(broken)
	check(admission == {"reason": "missing_source_reference", "item_data_ok": false, "evidence": [
		{"path": "item_data.graph[2].7", "blocker": "source_spell_unavailable"},
		{"path": "item_data.graph[2].7", "reference": missing},
		{"table": "ItemClass", "field": "ServiceRegionCode", "row": item, "reason": "source_field_missing_or_invalid"},
	]}, "missing source references retain their exact order and take precedence over exclusions")
	var second := {"excluded": true, "row": 2}
	var expiry := {"type": {"Name": "DeleteTime"}}
	var valid := {"item_class": {"ServiceRegionCode": ""}, "graph": [first, [second]], "bonuses": [expiry], "ok": true}
	admission = DROPS._current_host_condition_admission(valid)
	check(admission == {"reason": "unsupported_source_item_condition", "item_data_ok": true, "evidence": [
		{"path": "item_data.graph[0]", "reason": "source_child_declared_exclusion", "reference": first},
		{"path": "item_data.graph[1][0]", "reason": "source_child_declared_exclusion", "reference": second},
		{"table": "ItemBonus", "reference": expiry, "reason": "source_item_lifetime_not_represented_by_exact_host_DTO"},
	]}, "child exclusions and lifetime policy retain their exact paths and order")
	check(DROPS._current_host_condition_admission({"item_class": {"ServiceRegionCode": ""}, "graph": [null, 0, {"ok": true}]}).is_empty(),
		"valid source item conditions remain admitted")
	var document := {"_static_item_conditions": {}}
	var cached: Dictionary = DROPS._document_item_condition(document, "195371", valid)
	check(cached == admission and document._static_item_conditions.has("195371"), "static conditions remember the exact rejection and its evidence")
	cached.evidence[0]["path"] = "changed by caller"
	cached.evidence.clear()
	check(DROPS._document_item_condition(document, "195371", valid) == admission, "returned evidence cannot alter the cached condition")
	var second_npc := {"_static_item_conditions": {"195371": document._static_item_conditions["195371"]}}
	check(DROPS._document_item_condition(second_npc, "195371", valid) == admission, "NPCs sharing the exact item entry share its static condition")
	var ordinary := {"item_class": {"ServiceRegionCode":""}}
	check(DROPS._document_item_condition(document, "2", ordinary).is_empty() and document._static_item_conditions.has("2"),
		"an admitted condition is also remembered")
	check(DROPS._document_item_condition({"_static_item_conditions": {}}, "195371", ordinary).is_empty(),
		"a new source document does not inherit an earlier item's decision")

func drop_index_checks() -> void:
	const LARGE_ID: int = 4398046511104
	var sorted_ids := PackedFloat64Array([0, 4, 8, float(LARGE_ID)])
	check(DROPS._strictly_ordered_drop_ids(sorted_ids), "numeric ordered row IDs qualify for direct search")
	for ids: Array in [[8, 4], [4, 4], [1.5], [INF], [NAN], [9007199254740992.0]]:
		check(not DROPS._strictly_ordered_drop_ids(PackedFloat64Array(ids)), "invalid or unordered IDs take the existing validator")
	var previous: Dictionary = DROPS._current_drop_positions
	DROPS._current_drop_positions = {"ordered_ids": sorted_ids}
	check(DROPS._current_drop_position(0) == 1 and DROPS._current_drop_position(8) == 3 and DROPS._current_drop_position(LARGE_ID) == 4,
		"direct ID search preserves the original 1-based row positions")
	check(DROPS._current_drop_position(5) == 0 and DROPS._current_drop_position(9007199254740992) == 0, "missing row IDs stay missing")
	DROPS._current_drop_positions = previous
	var host: Dictionary = item("523", "weapon")
	var source := {"name":"native", "sourceId":"m523:item:523","source_m_native_item":true}
	var conflict := {"name":"conflict", "sourceId":"m523:item:523"}
	var unique := {host.name: host, source.name: source, conflict.name: conflict}
	check(DROPS._catalog_index(unique, "host") == {"523":[host]}, "legacy catalog index stays isolated from native items")
	check(DROPS._catalog_index(unique, "source") == {"523":[host],"m523:item:523":[source,conflict]}, "source index keeps all keys and exact ambiguities")
	unique.erase("conflict")
	check(DROPS._catalog_index(unique, "source") == {"523":[host],"m523:item:523":[source]}, "a resized catalog rebuilds its exact indexes")
	var replacement: Dictionary = source.duplicate()
	replacement["sourceId"] = "m523:item:524"
	unique[source.name] = replacement
	check(not DROPS._index_current(unique, [source]) and DROPS._catalog_index(unique, "source") == {"523":[host],"m523:item:524":[replacement]},
		"an in-place catalog entry replacement invalidates the previous source binding")

func unit_checks() -> void:
	source_condition_checks()
	drop_index_checks()
	var f: Dictionary = fixtures()
	var groups: Dictionary = DROPS.resolve(f.document, f.identity, f.catalog)
	check(groups.size() == 3 and groups["1"].variants.size() == 2, "fixture distinct bless variants preserved; quest blocked")
	check(groups["1"].variants["1:0"].source_rows.size() == 2, "duplicate row provenance preserved without added variant weight")
	check(DROPS.diagnostics.quest_rows_blocked == 1 and DROPS.diagnostics.unsupported_bless_rows == 2 and DROPS.diagnostics.missing_item_bindings == 1, "quest lost and stack bless excluded explicitly")
	var bad: Dictionary = f.identity.duplicate(true)
	bad.source_npc_id = 101
	check(DROPS.resolve(f.document, bad, f.catalog).is_empty(), "no NPC name fallback")
	bad = f.identity.duplicate(true); bad.source_sprite_id = 71
	check(DROPS.resolve(f.document, bad, f.catalog).is_empty(), "sprite mismatch rejected")
	bad = f.identity.duplicate(true); bad.source_name = "same display name different variant"
	check(DROPS.resolve(f.document, bad, f.catalog).is_empty(), "source variant identity mismatch rejected")
	var wrong: Dictionary = f.catalog.duplicate(true)
	wrong.by_name["fixture1"].sourceId = "999"
	check(not DROPS.resolve(f.document, f.identity, wrong).has("1"), "catalog ID mutation rejected")
	check(DROPS.catalog_index([f.catalog.by_name["fixture1"], f.catalog.by_name["fixture1"]]).is_empty(), "ambiguous runtime inventory name rejected")
	var separate: Dictionary = {"by_name":{}, "patch523_by_name":f.catalog.by_name}
	check(DROPS.resolve(f.document, f.identity, separate).size() == 3 and separate.by_name.is_empty(), "source encyclopedia lookup keeps legacy loot pool unchanged")
	var deferred: Dictionary = DROPS.resolve(f.document, f.identity, f.catalog, true)
	check(not deferred["1"].variants["1:0"].has("variant_record"), "host candidate binding does not clone every variant")
	var frozen := RandomNumberGenerator.new()
	var on_demand := RandomNumberGenerator.new()
	for seed_value: int in range(100):
		frozen.seed = seed_value
		on_demand.seed = seed_value
		var expected: Array[Dictionary] = LOOT.roll_patch523(groups, true, frozen)
		var actual: Array[Dictionary] = LOOT.roll_patch523(deferred, true, on_demand)
		check(expected == actual and frozen.state == on_demand.state, "deferred variants preserve complete loot/proof and RNG %d" % seed_value)
	var native_source: Dictionary = f.document.duplicate(true)
	var native_catalog: Dictionary = f.catalog.duplicate(true)
	var native_item: Dictionary = native_catalog.by_name["fixture2"]
	native_item["source_m_native_item"] = true
	var eager_native: Dictionary = DROPS.resolve(native_source, f.identity, native_catalog)
	var lazy_native: Dictionary = DROPS.resolve(native_source, f.identity, native_catalog, true)
	for seed_value: int in range(100):
		frozen.seed = seed_value
		on_demand.seed = seed_value
		var eager_pick: Dictionary = DROPS.pick(eager_native, "potion", "", frozen)
		var lazy_pick: Dictionary = DROPS.pick(lazy_native, "potion", "", on_demand)
		check(eager_pick == lazy_pick and frozen.state == on_demand.state, "exact native bless ownership keys remain identical %d" % seed_value)
		lazy_pick.item_record["name"] = "caller mutation"
		check(native_item.name == "fixture2", "picked DTO does not alias its catalog record")
	var rng := RandomNumberGenerator.new(); rng.seed = 523
	var reduced: Dictionary = f.document.duplicate(true)
	reduced.drops["100"].remove_at(1)
	var fewer: Dictionary = DROPS.resolve(reduced, f.identity, f.catalog)
	var a := RandomNumberGenerator.new(); var b := RandomNumberGenerator.new(); a.seed = 114; b.seed = 114
	for attempt: int in range(100):
		var first: Dictionary = DROPS.pick(groups, "equipment", "희귀", a)
		var second: Dictionary = DROPS.pick(fewer, "equipment", "희귀", b)
		check(first.source_m_drop_proof.bless_raw == second.source_m_drop_proof.bless_raw and first.quantity == 1, "duplicate source rows never increase weight/count")
	check(not DROPS.pick(groups, "potion", "", rng).is_empty(), "unique potion has no direct grade ban")
	check(DROPS.pick(groups, "equipment", "전설", rng).is_empty(), "successful grade never substitutes different grade")
	# All grades can be selected; unchanged field weights still exclude absent keys.
	for grade: String in LOOT.EQUIPMENT_GRADES:
		var changed: Dictionary = groups.duplicate(true); changed["1"].item.grade = grade
		check(not DROPS.pick(changed, "equipment", grade, rng).is_empty(), "candidate has no upper grade cap: "+grade)
	var field_rates: Dictionary = LOOT.NORMAL_EQUIPMENT_RATES
	for grade: String in ["일반", "고급", "희귀", "영웅"]:
		check(field_rates[grade] == {"일반":0.001,"고급":0.001,"희귀":0.001,"영웅":0.0005}[grade], "field chance (희귀 0.1%, 영웅 0.05%, 2026-12-07): "+grade)
	var edge: float = 0.0
	for grade: String in LOOT.EQUIPMENT_GRADES:
		var rate: float = float(field_rates.get(grade, 0.0))
		check(rate > 0 and LOOT.equipment_grade_for_draw(field_rates, edge+rate*0.5) == grade, "every field grade has an executable draw interval: "+grade)
		if grade in ["신화", "유일"]: check(rate == LOOT.BOSS_EQUIPMENT_RATES[grade], "new field rank reuses existing host rate: "+grade)
		if grade == "전설": check(is_equal_approx(rate, 0.0002), "field 전설 is 1/10 of the boss rate (2026-12-07)")
		edge += rate
	for grade: String in ["전설", "신화", "유일"]:
		var high: Dictionary = {"1":groups["1"].duplicate(true)}
		high["1"].item.grade = grade
		for variant: Dictionary in high["1"].variants.values(): variant.variant_record.grade = grade
		# The real PCG RNG seed exercises the unchanged production roll chain.
		# No probability or random method is overridden.
		# Search a seed (rates change with balance decisions, e.g. 영웅 0.5%).
		var yielded: bool = false
		for seed_value: int in range(2000000):
			rng.seed = seed_value
			var entries: Array[Dictionary] = LOOT.roll_patch523(high, false, rng)
			if not entries.is_empty() and entries[0].item_record.grade == grade:
				yielded = true
				break
		check(yielded, "ordinary production loot roll can yield "+grade)
	check(LOOT.BOSS_EQUIPMENT_RATES == {"일반":0.001,"고급":0.001,"희귀":0.001,"영웅":0.01,"전설":0.002,"신화":0.00025,"유일":0.00001}, "boss grade chances unchanged")
	for attempt: int in range(1000):
		var result: Array[Dictionary] = LOOT.roll_patch523(groups, false, rng)
		check(result.size() <= 3, "field bounded potion gear material rolls")
		for entry: Dictionary in result:
			check(entry.quantity == 1 and entry.source_m_drop_proof.required_quest_id == 0, "host quantity and quest exclusion")
	var legacy_potion: String = LOOT._pick_potion(["fixture2"], false, f.catalog, rng)
	check(legacy_potion == "fixture2", "legacy configured unique potion cap removed")
	var drop_methods: Array = (DROPS as Script).get_script_method_list().map(func(m: Dictionary) -> String: return str(m.name))
	check(not drop_methods.has("decode") and not drop_methods.has("install_zip") and not drop_methods.has("installed_path") and drop_methods.has("data"), "the retired drop-ZIP decoder and installer stay removed")
	check(not DROPS.equipment(item("3", "material")), "material slot cannot enter equipment rarity rolls")
	var native_potion: Dictionary = item("523", "consumable")
	native_potion["source_m_native_item"] = true
	native_potion["heal_spec"] = {"kind":"source_hp_dice", "HPRestoration":80,"HPRestorationDiceNumber":2,"HPRestorationDiceSpotCount":6}
	for sample: int in range(30):
		var amount: int = DROPS.healing_amount(native_potion, rng, 1)
		check(amount >= 82 and amount <= 92, "native healing uses exact dice range, not a guessed mean")
	var blessed_stack: Dictionary = DROPS.variant_item(native_potion, 2)
	check(blessed_stack.name != native_potion.name and blessed_stack.sourceId != native_potion.sourceId, "source stack blessing variants have distinct ownership keys")
	var coin: Dictionary = {"source_m_native_item":true,"source_category_name":"Currency","source_item_class_id":3242,"source_display_name":"변신 코인","source_m_drop_proof":{"source_item_class_id":3242,"bless_raw":1,"required_quest_id":0}}
	check(DROPS.wallet_name(coin) == "변신 제작 코인", "exact native coin uses existing host currency alias")
	coin.source_m_drop_proof.bless_raw = 2
	check(DROPS.wallet_name(coin).is_empty(), "blessed currency never merges into normal wallet")
	coin.source_m_drop_proof.bless_raw = 1; coin.source_m_drop_proof.required_quest_id = 1
	check(DROPS.wallet_name(coin).is_empty(), "quest currency never merges into unconditional wallet")

func capture(name_value: String) -> void:
	var directory: String = OS.get_environment("TWILIGHT_DROP_CAPTURE_DIR")
	if directory.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(directory)
	check(root.get_texture().get_image().save_png(directory.path_join(name_value+".png")) == OK, "actual rendered UI capture: "+name_value)

func world_checks() -> void:
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main startup")
	# With the original pack the admitted NPC registry that drop membership
	# reads comes with Main's deferred 523 field open; check after it.
	await QA.wait_for_aden_source(self, world)
	# The admitted field records as spawned now (the save reloads below
	# rebuild the field population without them).
	for value: Variant in world.field_population.records.values():
		if value is Dictionary and int(value.get("source_m_npc_id", 0)) > 0 and admitted_records.size() < 60: admitted_records.append((value as Dictionary).duplicate(true))
	world.field_population.set_process(false)
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world._clear_drops()
	var before: Dictionary = world.inventory.duplicate(true)
	var saved_sha: String = FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	# Actual native data test is opt-in; CI uses only synthetic rule tests above.
	var document: Dictionary = DROPS.data()
	if not document.is_empty():
		# Since d05d3d784 data() is the reference document of the verified
		# original tables (input_kind current523_original_reference_rows); the
		# historical sidecar and its precomputed "counts" are excluded. The same
		# figures are counted from the original NpcItemDropView rows here.
		var drop_rows: Array[Dictionary] = SOURCE_ROWS.rows("NpcItemDropView")
		var exact: Dictionary = {}
		var variants: Dictionary = {}
		var drop_items: Dictionary = {}
		for row: Dictionary in drop_rows:
			var key: String = "%d:%d:%d:%d" % [int(row.NpcClassID), int(row.ItemClassID), int(row.Bless), int(row.RequiredQuestID)]
			exact[key] = int(exact.get(key, 0)) + 1
			var pair: String = "%d:%d" % [int(row.NpcClassID), int(row.ItemClassID)]
			if not variants.has(pair): variants[pair] = {}
			variants[pair]["%d:%d" % [int(row.Bless), int(row.RequiredQuestID)]] = true
			drop_items[int(row.ItemClassID)] = true
		var duplicate_extra: int = 0
		for count: int in exact.values(): duplicate_extra += count - 1
		var with_variants: int = variants.values().filter(func(set: Dictionary) -> bool: return set.size() > 1).size()
		evidence["original_drop_counts"] = {"rows": drop_rows.size(), "duplicate_extra_rows": duplicate_extra, "pairs_with_condition_variants": with_variants, "items": drop_items.size()}
		check(drop_rows.size() == 46854 and duplicate_extra == 2582 and with_variants == 1858, "real 523 counts: " + str(evidence.original_drop_counts))
		if int(document.get("schema", 1)) == 2:
			var unresolved: Array = []
			for item_id: int in drop_items:
				if DROPS.definition_id(str(item_id)).is_empty(): unresolved.append(item_id)
			check(drop_items.size() == 2379 and unresolved.is_empty(), "all source item IDs mapped by an exact native definition (unresolved %d)" % unresolved.size())
			check(DROPS.definition_count() >= 2379, "full original drop and guaranteed-reward dependency joins preserved")
			for key: String in document.native_item_ids:
				var definition: Dictionary = DROPS.cached_definition(key)
				# The catalog registration (patch523_monster_drops register loop)
				# reads only definitions that carry a native record; the current
				# raw definitions leave native records to the item supplier.
				var source_record: Dictionary = definition.get("native_record", {})
				if source_record.is_empty(): continue
				var registered: Dictionary = world.loot_catalog.patch523_by_name.get(str(source_record.name), {})
				# Awakening books (각성서) are owned by the typed awakening supply
				# (native_awakening_supply.gd IDS), whose record is named from the
				# original DescData_Korean display text (75184 -> "희귀 각성서 (각인)"),
				# not from ItemClass.Name ("[변신/마법인형/성물각성] 희귀 변신/마법인형/성물 각성서 (각인)").
				if registered.is_empty() and int(key) in AWAKENING_SUPPLY.IDS:
					registered = world.loot_catalog.patch523_by_name.get(str(AWAKENING_SUPPLY.record(int(key)).get("name", "")), {})
				var registered_ok: bool = registered.get("source_item_class_id", -1) == int(key) and registered.get("sourceId") == "m523:item:"+key
				var same_name: Array = []
				if not registered_ok:
					for row: Variant in world.catalog_db.get("아이템", []):
						if row is Dictionary and str(row.get("name", "")) == str(source_record.name): same_name.append([row.get("sourceId"), row.get("source"), row.get("slot")])
				check(registered_ok, "native item catalog exact ID: %s (%s; catalog rows with this name: %s)" % [key, str(source_record.name), str(same_name)])
		var record: Dictionary = world.BASE508.npc_record(382, {"is_boss":true,"atk":8,"speed":70.0,"drop":[]})
		# As Monster.setup: the world's NPC catalog projects (admits) the record
		# and is the admitted registry DROPS.identity() reads; without it every
		# identity stays current523_admitted_npc_registry_unavailable.
		var npc_catalog: Variant = world.patch523_npc_spells.get("catalog") if world.get("patch523_npc_spells") != null else null
		if npc_catalog != null and npc_catalog.has_method("project_actor_record"):
			var projected: Variant = npc_catalog.project_actor_record(record)
			if projected is Dictionary: record = projected
		var native_identity: Dictionary = DROPS.identity(record, npc_catalog)
		evidence["boots_identity"] = native_identity
		var groups: Dictionary = DROPS.candidates(native_identity, world.loot_catalog)
		check(groups.has("582") and groups["582"].variants.has("2:0"), "real 523 blessed boots resolve by exact ID")
		var one: Dictionary = {"582":groups.get("582", {}).duplicate(true)}
		one["582"].variants.erase("1:0") # Select the real blessed row to test physical transfer.
		var rng := RandomNumberGenerator.new(); rng.seed = 11
		var chosen: Dictionary = DROPS.pick(one, "equipment", "희귀", rng)
		check(chosen.get("item_record", {}).get("bless_state") == "blessed", "real original bless reaches entry")
		var view: Button = world._spawn_ground_drop(chosen.item_name, world.player.global_position, 1, "523", DROPS.ground_metadata(chosen))
		check(view != null and world.inventory == before, "real source equipment floor before inventory")
		if view != null:
			view.set("visible_since", Time.get_ticks_msec()-900)
			var floor_record: Dictionary = world.ground_loot.records[str(view.get_meta("id"))]
			var id: String = floor_record.physical_item.id
			check(not view.tooltip_text.contains("523") and not view.tooltip_text.contains("원본#"), "the floor tooltip shows no developer source text (2026-11-20)")
			check(world._collect_ground_drop(view), "actual ground pickup")
			# Owned items keep no drop provenance (#709, user 2026-11-19 "어떤몬스터가
			# 떨어트렸는가 같은 ... 데이터 다 삭제"); the floor entry keeps it (line below
			# "real kill roll keeps NPC-specific provenance") because pickup reads it.
			check(world.item_instances.has(id) and world.item_instances[id].bless_state == "blessed" and not world.item_instances[id].record.has("source_m_drop_proof"), "physical ownership and bless survive pickup; the owned record keeps no drop provenance (#709)")
			check(world._save_game(true) == OK, "source physical equipment saved")
			world._load_game(true)
			check(world.item_instances.has(id) and world.item_instances[id].record.bless_state == "blessed", "source physical equipment survives actual save load")
			world.field_population.set_process(false)
			world._clear_monsters()
		if int(document.get("schema", 1)) == 2:
			await native_item_world_checks(world, document)
		# Original spawn admission (patch523_spawn_policy.admit) takes only a
		# full placement record (Land/Territory/SpawnView/TerritoryLink
		# context); an NPC-ID-only record is held as partial_source_identity.
		# The actual Monster checks use an admitted field record whose original
		# drop rows resolve (boots 382 above stay the exact-ID item checks).
		var spawned: Dictionary = await spawn_native_monster(world)
		evidence["native_monster"] = spawned.get("evidence", {})
		var monster: TwilightMonster = spawned.get("monster")
		check(monster != null and DROPS.native(monster.loot_source_identity), "actual Monster.setup exact native identity: " + str(evidence.native_monster))
		if monster == null:
			world.queue_free()
			await process_frame
			return
		var drop_npc: int = int(spawned.npc)
		groups = spawned.groups
		world._clear_drops(); before = world.inventory.duplicate(true)
		# Use World's actual boss policy and roll inputs. A boss-only seed does
		# not promise loot for a field monster. World pays adena separately and
		# excludes retired entries, so neither is a positive floor fixture.
		var successful_seed: int = -1
		var expected_floor: Array = []
		var boss_rolls: bool = monster.rolls_boss_drops()
		var quest_eligibility: Variant = world.get_meta("base508_drop_quest_eligibility", {})
		if not quest_eligibility is Dictionary: quest_eligibility = {}
		# Same bounded seed search as native_item_world_checks below. With the
		# real field rates even a normal rare-gear fixture can need >1000 seeds.
		for seed_value: int in range(100000):
			rng.seed = seed_value
			var rolled: Array[Dictionary] = LOOT.roll_detailed(monster.drop_items, boss_rolls, world.loot_catalog, rng, monster.monster_name, monster.loot_source_identity, world._kill_map_id(), {}, quest_eligibility)
			expected_floor = rolled.filter(func(entry: Dictionary) -> bool: return not HUNT_ADENA.is_adena_drop(entry) and not RETIRED_ITEMS.retired_reference(str(entry.get("item_name", ""))) and not RETIRED_ITEMS.record(entry.get("item_record", {})))
			if not expected_floor.is_empty(): successful_seed = seed_value; break
		evidence["world_roll"] = {"npc":drop_npc,"boss_rolls":boss_rolls,"seed":successful_seed,"groups":groups.keys(),"position":str(monster.global_position),"walkable":world._is_walkable_world(monster.global_position),"expected_floor":expected_floor.map(func(entry: Dictionary) -> Dictionary: return {"name":entry.get("item_name"),"item_class_id":entry.get("source_m_drop_proof",{}).get("source_item_class_id"),"quantity":entry.get("quantity")})}
		check(successful_seed >= 0, "deterministic seed exercises a real configured drop")
		world.rng.seed = maxi(0, successful_seed)
		world._roll_drop(monster)
		evidence.world_roll["actual_floor"] = world.ground_loot.records.values().map(func(entry: Dictionary) -> Dictionary: return {"name":entry.get("item_name"),"quantity":entry.get("quantity")})
		evidence.world_roll["inventory_unchanged"] = world.inventory == before
		check(not world.ground_loot.records.is_empty() and world.inventory == before, "actual Monster World roll only creates ground loot")
		for floor_record: Dictionary in world.ground_loot.records.values():
			check(floor_record.get("item_record", {}).get("source_m_drop_proof", {}).get("source_npc_id") == drop_npc, "real kill roll keeps NPC-specific provenance")
		monster.died.connect(world._on_monster_died)
		monster.take_damage(monster.hp+1)
		var after_death_count: int = world.ground_loot.records.size()
		check(monster.dead and int(monster.get_meta("rewarded_life_id", -1)) == monster.life_id, "actual damage death signal reaches World reward transaction")
		world._on_monster_died(monster)
		check(world.ground_loot.records.size() == after_death_count and world.inventory == before, "duplicate death cannot duplicate native loot or grant directly")
		world.hud.open_catalog("아이템")
		world.hud.catalog_search.text = "지식의 부츠"
		world.hud._refresh_catalog_list("지식의 부츠")
		var selected_index: int = -1
		for index: int in range(world.hud.catalog_results.size()):
			# With the pack the boots are the native record "m523:item:582"
			# (the exact-ID registration check above); "582" is the Inven host row.
			if str(world.hud.catalog_results[index].get("sourceId", "")) in ["582", "m523:item:582"]: selected_index = index; break
		check(selected_index >= 0, "actual catalog search finds exact source ID")
		if selected_index >= 0: world.hud._select_catalog_index(selected_index)
		check(world.hud.catalog_detail.text.contains("523 원본 드랍원") and world.hud.catalog_detail.text.contains("축복"), "actual item catalog renders original source conditions")
		world.hud._set_catalog_detail_view(true)
		await capture("patch523-item-drop-sources")
		monster.retire_for_pool()
		check(monster.loot_source_identity.is_empty(), "pool retirement clears native loot identity")
		monster.free()
	else:
		check(DROPS.candidates({"kind":DROPS.KIND,"source_npc_id":382}, world.loot_catalog).is_empty(), "missing pack fails closed")
		check(DROPS.source_text({}).contains("원본 정의 표를 읽지 못했습니다"), "missing original tables shown in catalog")
		check(not FileAccess.file_exists(world.save_path()) or FileAccess.get_sha256(world.save_path()) == saved_sha, "missing optional pack never changes save bytes")
	world.hud.open_settings_info(true)
	await process_frame
	var settings: Node = world.hud.find_child("Patch523DropSettings", true, false)
	check(settings != null and not settings.has_method("_selected"), "the drop settings widget stays, without the retired ZIP installer")
	await capture("patch523-drop-install-settings")
	world.queue_free()
	await process_frame

func native_item_world_checks(world: TwilightWorld, document: Dictionary) -> void:
	var native_id: String = "126592" # Formerly unmapped engraved Helvain source weapon.
	var native_group: Dictionary = native_group_for_item(world, document, native_id)
	check(not native_group.is_empty(), "previously unmapped legendary source weapon resolves from its real NPC row")
	if native_group.is_empty(): return
	# The seed is searched with the unchanged production roll (as the kill
	# roll). Field legendary gear is 0.02% (loot_drop NORMAL_EQUIPMENT_RATES,
	# user 2026-12-07 "희귀~전설까지 1/10으로"), so the former fixed seed 501
	# no longer rolls it; about one seed in 5000 does.
	var rng := RandomNumberGenerator.new()
	var results: Array[Dictionary] = []
	for seed_value: int in range(100000):
		rng.seed = seed_value
		results = LOOT.roll_patch523(native_group, false, rng)
		if not results.is_empty(): break
	check(not results.is_empty() and results[0].item_record.grade == "전설", "ordinary full production roll yields exact native legendary weapon (grade %s)" % (str(results[0].item_record.get("grade", "")) if not results.is_empty() else "no roll"))
	if results.is_empty(): return
	var entry: Dictionary = results[0]
	var name_value: String = str(entry.item_name)
	var old_count: int = int(world.inventory.get(name_value, 0))
	var view: Button = world._spawn_ground_drop(name_value, world.player.global_position, 1, "native523", DROPS.ground_metadata(entry))
	check(view != null and int(world.inventory.get(name_value, 0)) == old_count, "native ID goes to floor before ownership")
	if view == null: return
	view.set("visible_since", Time.get_ticks_msec()-900)
	var instance_id: String = str(world.ground_loot.records[str(view.get_meta("id"))].physical_item.id)
	check(world._collect_ground_drop(view), "native legendary weapon actually collected")
	check(world.item_instances[instance_id].record.sourceId == "m523:item:"+native_id and int(world.inventory.get(name_value, 0)) == old_count+1, "native source ID ownership preserved")
	check(not entry.item_record.get("small_damage", 0) == 0 and not entry.item_record.get("large_damage", 0) == 0, "native source weapon damage fields mapped")
	world._equip_or_acquire_item(entry.item_record, false, instance_id)
	check(world.equipped_items.get("weapon", {}).get("instance_id") == instance_id, "native source weapon reaches real equipment UI state")
	check(world._save_game(true) == OK, "native item ownership saved")
	world._load_game(true)
	world.field_population.set_process(false); world._clear_monsters()
	check(world.item_instances.has(instance_id) and world.item_instances[instance_id].record.sourceId == "m523:item:"+native_id, "native identity survives actual save reload")
	var record: Dictionary = world.item_instances[instance_id].record
	check(int(record.get("source_item_class_id", -1)) == int(native_id) and not record.has("source_m_drop_proof"), "native item class survives save reload without drop provenance (#709)")
	check(DROPS.equipment_error({"source_m_native_item":true,"source_class_names":["마법사"]}, "기사", 90) != "", "source class restriction not widened")
	check(DROPS.equipment_error({"source_m_native_item":true,"source_level_limit_min":90}, "기사", 1) != "", "source level restriction not widened")
	world.hud.open_catalog("아이템")
	world.hud.catalog_search.text = name_value
	world.hud._refresh_catalog_list(name_value)
	if not world.hud.catalog_results.is_empty(): world.hud._select_catalog_index(0)
	check(world.hud.catalog_detail.text.contains("126592") and world.hud.catalog_detail.text.contains("작은 대상 무기 대미지"), "native item source ID and real weapon options shown in live detail")
	world.hud._set_catalog_detail_view(true)
	await capture("patch523-native-legendary-item")
	for source_id: String in ["26", "3242", "236"]:
		var group: Dictionary = native_group_for_item(world, document, source_id)
		check(not group.is_empty(), "native currency/potion has an eligible source membership: %s %s" % [source_id, JSON.stringify(group_lookup)])
		if group.is_empty(): continue
		var kind: String = "potion" if source_id == "236" else "currency"
		var selected: Dictionary = DROPS.pick(group, kind, "", rng)
		check(not selected.is_empty(), "native currency/potion entry selected: "+source_id)
		if selected.is_empty(): continue
		var currency_before: int = world.gold if source_id == "26" else int(world.inventory.get("변신 제작 코인", 0))
		var native_name: String = str(selected.item_name)
		var native_before: int = int(world.inventory.get(native_name, 0))
		var drop: Button = world._spawn_ground_drop(native_name, world.player.global_position, 1, "native523", DROPS.ground_metadata(selected))
		check(drop != null, "native currency/potion floor spawn: "+source_id)
		if drop == null: continue
		drop.set("visible_since", Time.get_ticks_msec()-900)
		check(world._collect_ground_drop(drop), "native currency/potion pickup: "+source_id)
		if source_id == "26":
			check(world.gold == currency_before+1 and int(world.inventory.get(native_name, 0)) == native_before, "source Adena goes through ground pickup into actual gold")
		elif source_id == "3242":
			check(int(world.inventory.get("변신 제작 코인", 0)) == currency_before+1 and int(world.inventory.get(native_name, 0)) == native_before, "source coin goes through ground pickup into existing currency")
		else:
			check(int(world.inventory.get(native_name, 0)) == native_before+1, "source potion ownership granted after pickup")
			world.item_use_cooldowns[world.HP_POTION_COOLDOWN_KEY] = 0.0
			world.hp = maxi(1, world._effective_max_hp()-100)
			var hp_before: int = world.hp
			world._use_quick_item(native_name)
			check(world.hp > hp_before and int(world.inventory.get(native_name, 0)) == native_before, "real source potion consumes one and heals through native dice adapter")
	check(world._save_game(true) == OK, "new native currency and potion state save")

## The first admitted field record (as field_population spawns it) whose
## actual Monster.setup gives a native loot identity with resolved original
## drop candidates.
func spawn_native_monster(world: TwilightWorld) -> Dictionary:
	var tried: int = 0
	var holds: Dictionary = {}
	for candidate: Dictionary in admitted_records:
		tried += 1
		var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(monster)
		var accepted: bool = monster.setup((candidate as Dictionary).duplicate(true), world.player, world, null)
		if not accepted or not is_instance_valid(monster):
			var reason: String = str(monster.get_meta("patch523_spawn_hold", "")) if is_instance_valid(monster) else "freed"
			holds[reason] = int(holds.get(reason, 0)) + 1
			await process_frame
			continue
		var groups: Dictionary = DROPS.candidates(monster.loot_source_identity, world.loot_catalog) if DROPS.native(monster.loot_source_identity) else {}
		if groups.is_empty():
			holds["no_resolved_drop"] = int(holds.get("no_resolved_drop", 0)) + 1
			monster.free()
			continue
		monster.global_position = world.player.global_position
		var npc: int = int(monster.loot_source_identity.get("source_npc_id", -1))
		return {"monster":monster, "groups":groups, "npc":npc, "evidence":{"npc":npc, "groups":groups.size(), "tried":tried, "holds":holds}}
	return {"evidence":{"tried":tried, "holds":holds, "records":admitted_records.size()}}

## The drop document resolves NPC memberships lazily (one NPC per
## candidates() call; data().drops holds only NPCs already resolved), so the
## NPCs that drop an item are found in the original NpcItemDropView rows and
## resolved through the production path: the NPC catalog projects (admits)
## the record, DROPS.identity() reads that registry, DROPS.candidates() binds.
func native_group_for_item(world: TwilightWorld, _document: Dictionary, item_id: String) -> Dictionary:
	var npc_ids: Array[int] = []
	for row: Dictionary in SOURCE_ROWS.rows("NpcItemDropView"):
		if int(row.ItemClassID) == int(item_id) and int(row.RequiredQuestID) == 0 and not npc_ids.has(int(row.NpcClassID)): npc_ids.append(int(row.NpcClassID))
	# NPCs admitted on the opened field first (their membership is already
	# admitted), then the other original rows.
	var admitted: Dictionary = {}
	for value: Dictionary in admitted_records: admitted[int(value.get("source_m_npc_id", 0))] = true
	var ordered: Array[int] = npc_ids.filter(func(id: int) -> bool: return admitted.has(id))
	ordered.append_array(npc_ids.filter(func(id: int) -> bool: return not admitted.has(id)))
	var npc_catalog: Variant = world.patch523_npc_spells.get("catalog") if world.get("patch523_npc_spells") != null else null
	group_lookup = {"npcs":npc_ids.size(), "admitted_first":npc_ids.size()-ordered.size()+ordered.filter(func(id: int) -> bool: return admitted.has(id)).size(), "tried":0, "native":0, "bound_other":0, "reasons":{}}
	for npc_id: int in ordered.slice(0, 150):
		group_lookup.tried += 1
		var record: Dictionary = world.BASE508.npc_record(npc_id, {"atk":8,"speed":70.0,"drop":[]})
		if npc_catalog != null and npc_catalog.has_method("project_actor_record"):
			var projected: Variant = npc_catalog.project_actor_record(record)
			if projected is Dictionary: record = projected
		var identity: Dictionary = DROPS.identity(record, npc_catalog)
		if not DROPS.native(identity):
			var why: String = str(identity.get("reason", identity.get("status", "not_native")))
			group_lookup.reasons[why] = int(group_lookup.reasons.get(why, 0)) + 1
			continue
		group_lookup.native += 1
		var candidates: Dictionary = DROPS.candidates(identity, world.loot_catalog)
		if candidates.has(item_id): return {item_id:candidates[item_id]}
		if not candidates.is_empty(): group_lookup.bound_other += 1
		if not group_lookup.has("binding"):
			# The production binding passes' own reason for this item.
			var original: Dictionary = DROPS._current_source_document(identity)
			if not original.is_empty():
				var admissions: Dictionary = {}
				var host: Dictionary = DROPS._current_host_bindings(original, world.loot_catalog, admissions)
				var bound: Dictionary = DROPS._current_native_bindings(host, world.loot_catalog, identity, admissions)
				var native_record: Dictionary = DROPS.definition_id(item_id).get("native_record", {})
				group_lookup["binding"] = {"npc":npc_id, "unresolved":str(bound.get("unresolved_item_ids", {}).get(item_id, "")), "host":str(bound.get("host_binding_problems", {}).get(item_id, "")),
					"native_record":str(native_record.get("name", "")), "catalog_by_source":(world.loot_catalog.patch523_by_name as Dictionary).values().filter(func(v: Variant) -> bool: return v is Dictionary and str(v.get("sourceId", "")) == "m523:item:"+item_id).map(func(v: Dictionary) -> String: return str(v.get("name", "")))}
	return {}

func run() -> void:
	unit_checks()
	await world_checks()
	print("PATCH523_MONSTER_DROPS_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"original_data_loaded":not DROPS.data().is_empty()}))
	quit(0 if failures.is_empty() else 1)
