extends SceneTree
## Compiled equipment records are decoded from storage once while worn items
## are checked again and again (compiled_record_cache.gd). Actual Main with
## synthetic native equipment in every slot: every value must equal the read
## without the cache, before and after edits, and a kept record cannot change.
## No original pack bytes. --bench=1 prints desktop timings (not phone
## timings); add --cache=0 for the same harness with the reads as before.
const QA = preload("res://tests/qa_class_selection.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const CACHE = preload("res://scripts/crafting/compiled_record_cache.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const BASE_ID := 987650000
var checks: int = 0
var failures: Array[String] = []
var world: Node
var stored: Object

class CountingRecords extends RefCounted:
	var inner: Object
	var reads: int = 0
	func has(id: String) -> bool: return inner.has(id)
	func read(id: String) -> Variant:
		reads += 1
		return inner.read(id)

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COMPILED_RECORD_CACHE_FAIL ", label)

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func native(slot: String, id: int) -> Dictionary:
	var row: Dictionary = {"name":"시험 장비 " + slot, "source":"lineagem_patch523", "source_snapshot":"patch523",
		"sourceId":"m523:item:%d" % id, "sourceUrl":"", "source_item_class_id":id, "source_m_native_item":true,
		"source_display_name":"시험 장비 " + slot, "source_bless_raw":1, "slot":slot, "type":slot, "grade":"영웅",
		"source_is_stackable":false, "source_test_item":false, "source_level_limit_min":0, "source_level_limit_max":0,
		"source_class_ids":[1,2,3,4,5,6,7,8], "source_equip_slot_ids":[3], "source_class_names":[], "source_unresolved_class_ids":[],
		"source_condition_pending":[]}
	var original: Dictionary = {}
	for i: int in 40: original["Field%d" % i] = i
	row["source_original_item"] = original
	var bonuses: Array = []
	for i: int in 8: bonuses.append({"field":"b%d" % i, "value":i, "row":{"ID":i, "BonusTypeID":i, "Value":i}})
	row["source_mapped_bonuses"] = bonuses
	return row

func runtime_row() -> Dictionary:
	var options: Dictionary = {}
	var extras: Dictionary = {}
	var invokes: Dictionary = {}
	var option: Dictionary = {"ID":77, "InvokeOptionTypeID":3, "Param1":10, "BySpellAttack":false}
	for key: String in ["AttackTypeID","Param2","Param3","Param4","Param5","Param6","MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind"]: option[key] = 0
	for bless: String in ["1", "2"]:
		options[bless] = {}; extras[bless] = {}; invokes[bless] = {}
		for level: int in 21:
			options[bless][str(level)] = {"damage":level + int(bless), "accuracy":level, "xp_pct":0.5 * level, "ain_saving_pct":0.25 * level}
			extras[bless][str(level)] = {"source_pvp_flat_reduction_ignore":level, "criticalFlat":level, "hp_recovery":level}
			invokes[bless][str(level)] = [{"row_id":1000 + level, "kind":"attack_fixed_damage", "probability":10000 * level, "option":option}]
	return {"options":options, "extra_options":extras, "invokes":invokes, "blessing":{}, "unconnected_effect_row_ids":[]}

func equip(cached: bool) -> void:
	var book: Object = world.patch523_equipment
	var items: Dictionary = {}
	var runtime: Dictionary = {}
	# More items than the cache keeps, for the single catalog pass.
	for at: int in range(1, 401):
		var slot: String = world.EQUIPMENT_SLOT_ORDER[(at - 1) % world.EQUIPMENT_SLOT_ORDER.size()]
		var row: Dictionary = native(slot, BASE_ID + at)
		items[str(BASE_ID + at)] = {"catalog_record":row.duplicate(true)}
		runtime[str(BASE_ID + at)] = runtime_row()
		if at > world.EQUIPMENT_SLOT_ORDER.size(): continue
		world.catalog_item_by_source_id[row.sourceId] = row
		var uid: String = "worn-%d" % at
		world.item_instances[uid] = {"name":row.name, "record":row.duplicate(true), "level":7}
		var worn: Dictionary = row.duplicate(true)
		worn.instance_id = uid
		world.equipped_items[slot] = worn
	book.data = {"items":items, "equipment_runtime":runtime, "enchantment":{"InvokeOption":[]}}
	book.digest = "compiled-record-cache-fixture"
	book._model_key = "compiled-record-cache-fixture-v1"
	book._offload_catalog_records(null, null)
	stored = book._records
	ck(stored != null and book._runtime != null, "compiled records are read from storage")
	# Main puts the cache in place when it applies a loaded model.
	world._apply_loaded_patch523_equipment()
	if not cached: book._records = stored
	else:
		ck(not is_same(book._records, stored), "Main installs the cache on the loaded model")
		var installed: Object = book._records
		CACHE.install(book)
		ck(is_same(book._records, installed), "installed once per model")
	world._invalidate_equipment_static()
	world._all_equipped_records()
	# A publish pins every receipt with its rank table, as in play.
	world._update_hud()
	ck(world.item_instances["worn-1"].record.has("patch523_effect_basis"), "receipts are pinned as after a publish")

## Everything the per-second, HUD and attack paths read from worn equipment.
func snapshot() -> PackedByteArray:
	var rows: Array = []
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items[slot]
		if worn.is_empty(): continue
		rows.append([slot, world._physical_enhancement_record(worn), world._equipment_enchantment_for_stats(slot, worn)])
	rows.append(COMBAT.active(world, "attack_fixed_damage"))
	rows.append(world._blessing_consumption_reduction_percent())
	return var_to_bytes(rows)

func same(label: String) -> void:
	var cache: Object = world.patch523_equipment._records
	var actual: Array = [snapshot(), snapshot(), snapshot()]
	world.patch523_equipment._records = stored
	var expected: PackedByteArray = snapshot()
	world.patch523_equipment._records = cache
	ck(actual[0] == expected and actual[1] == expected and actual[2] == expected, label)

func behavior() -> void:
	var book: Object = world.patch523_equipment
	var cache: Object = book._records
	ck(not COMBAT.active(world, "attack_fixed_damage").is_empty(), "fixture has attack invokes")
	same("unchanged equipment")
	var weapon: Dictionary = world.equipped_items.weapon
	var owned: Dictionary = world.item_instances[weapon.instance_id]
	owned.level = 9
	same("another rank")
	owned.record["source_level_limit_min"] = 3
	ck(not book.catalog_identity_matches(owned.record, str(weapon.source_item_class_id)), "a changed receipt still fails the identity check")
	same("edited receipt")
	owned.record["source_level_limit_min"] = 0
	ck(book.catalog_identity_matches(owned.record, str(weapon.source_item_class_id)), "a restored receipt matches again")
	world.item_instances.erase(weapon.instance_id)
	same("missing receipt")
	world.item_instances[weapon.instance_id] = owned
	# Storage reads.
	var counter := CountingRecords.new()
	counter.inner = stored
	cache.source = counter
	for i: int in 3: snapshot()
	counter.reads = 0
	for i: int in 3: snapshot()
	ck(counter.reads == 0, "unchanged equipment decodes no record again (%d)" % counter.reads)
	# One pass over the catalog (three reads each) evicts no worn item.
	for at: int in range(1, 401):
		for turn: int in 3: book.record_view(str(BASE_ID + at))
	counter.reads = 0
	snapshot()
	ck(counter.reads == 0 and cache._kept.size() <= cache.LIMIT, "a catalog pass leaves the worn records in place")
	for at: int in range(100, 201):
		for turn: int in 5: book.record_view(str(BASE_ID + at))
	ck(cache._kept.size() == cache.LIMIT and cache._asked.size() <= cache.ASKED_LIMIT, "kept records are bounded")
	cache.source = stored
	same("after eviction")
	# Copies are the caller's own; the kept record cannot be edited.
	var id: String = str(BASE_ID + 1)
	for i: int in 5: book.catalog_record_of(id)
	var copy: Dictionary = book.compiled_record(id)
	copy["name"] = "edited"
	copy.source_original_item["Field1"] = 99
	copy.source_mapped_bonuses[0]["value"] = 99
	copy.source_class_ids.append(9)
	ck(copy.name == "edited" and copy.source_original_item.Field1 == 99 and copy.source_mapped_bonuses[0].value == 99 and copy.source_class_ids.size() == 9, "a copied record is writable at every depth")
	var kept: Dictionary = book.catalog_record_of(id)
	ck(kept.is_read_only() and kept.source_original_item.is_read_only() and kept.source_mapped_bonuses[0].is_read_only(), "a kept record is read only")
	ck(var_to_bytes(kept) == var_to_bytes(stored.read(id)), "a kept record equals storage")
	ck(book.catalog_record_of("5").is_empty() and cache.has(id) and not cache.has("5") and cache.read("5") == null, "unknown items stay unknown")
	# Another model never sees the previous model's records.
	book._model_key = "compiled-record-cache-fixture-v2"
	var items: Dictionary = {id:{"catalog_record":native("weapon", BASE_ID + 1).merged({"name":"다른 규칙"}, true)}}
	book.data = {"items":items, "equipment_runtime":{}, "enchantment":{}}
	book._offload_catalog_records(null, null)
	CACHE.install(book)
	for i: int in 6: ck(book.catalog_record_of(id).name == "다른 규칙", "a reloaded model is read anew")

func stat(times: Array) -> Dictionary:
	times.sort()
	var total: float = 0.0
	for value: float in times: total += value
	var n: int = times.size()
	return {"n":n, "mean":snappedf(total / n, 0.001), "p95":snappedf(times[int(n * 0.95)], 0.001), "p99":snappedf(times[int(n * 0.99)], 0.001), "max":snappedf(times[-1], 0.001)}

func timed(count: int, work: Callable) -> Dictionary:
	var times: Array = []
	for i: int in count:
		var started: int = Time.get_ticks_usec()
		work.call()
		times.append((Time.get_ticks_usec() - started) / 1000.0)
	return stat(times)

## The phone has the definition archive open and resolves it once per frame;
## without it every identity read looks for eight files.
func installed_definitions() -> void:
	DirAccess.make_dir_recursive_absolute(DEFINITIONS.INSTALLED.get_base_dir())
	# With a pack this path is a link to the pack's own table archive: writing
	# through it would replace the original for every later check.
	if FileAccess.file_exists(DEFINITIONS.INSTALLED): DirAccess.remove_absolute(DEFINITIONS.INSTALLED)
	var file := FileAccess.open(DEFINITIONS.INSTALLED, FileAccess.WRITE)
	file.store_8(0)
	file.close()
	DEFINITIONS._archive = ZIPReader.new()
	DEFINITIONS._archive_path = DEFINITIONS.INSTALLED
	DEFINITIONS._verified_sha = "bench"
	DEFINITIONS._verified_bytes = 1

func bench() -> void:
	installed_definitions()
	for i: int in 5: world._process_slow(1.0)
	var result: Dictionary = {}
	result["slow_tick"] = timed(200, func() -> void: world._process_slow(1.0))
	result["update_hud"] = timed(100, func() -> void: world._update_hud())
	result["attack_invokes"] = timed(200, func() -> void: COMBAT.active(world, "attack_fixed_damage"))
	world.set_process(true)
	for i: int in 120: await process_frame
	# An attack every 40 frames beside the once-a-second tick (60 fps steps).
	var frames: Array = []
	for i: int in 6000:
		var started: int = Time.get_ticks_usec()
		if i % 40 == 20: COMBAT.active(world, "attack_fixed_damage")
		await process_frame
		frames.append((Time.get_ticks_usec() - started) / 1000.0)
	result["frame"] = stat(frames)
	print("COMPILED_RECORD_CACHE_BENCH ", JSON.stringify(result))

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	ck(QA.enter_game(world), "actual Main started")
	for i: int in 4: await process_frame
	equip(arg("cache", "1") == "1")
	if arg("bench", "0") == "1": await bench()
	else: behavior()
	world.queue_free()
	await process_frame
	print("COMPILED_RECORD_CACHE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
