extends SceneTree
## Start-up work that used to repeat per registered item:
## - the item weight index is built once while the world starts (it was built
##   about a dozen times, 30,000 original records per pass) and equals a fresh
##   full build of the final catalog;
## - catalog name lookups extend their index when records are appended;
## - the cash-shop owner lookup equals the former whole-catalog scan.
## Real input (optional): -- --source523-pack=<installed pack folder>.
const LOOKUP = preload("res://scripts/catalog_item_lookup.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const JADE = preload("res://scripts/shop/dragon_jade523.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and failures.size() < 20: failures.append(label)

func _linear(rows: Array, item_name: String) -> Dictionary:
	for row: Variant in rows:
		if row is Dictionary and str(row.get("name", "")) == item_name: return row
	return {}

func _scan_owner(rows: Array, item_id: int) -> Dictionary:
	for row: Dictionary in rows:
		if row.get("source") in [CASH.TAG, CASH.ITEM_TAG] or bool(row.get("source_m_native_item", false)) or str(row.get("name", "")).contains(" · 원본#"): continue
		var sid: String = str(row.get("sourceId", ""))
		if int(row.get("source_item_class_id", -1)) == item_id or int(row.get("source523_shop_item_id", -1)) == item_id or (row.get("source") == "inven" and sid == str(item_id)):
			return row
	return {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Appends extend the name index instead of rebuilding it.
	var rows: Array = []
	for index: int in 50: rows.append({"name":"item%d" % (index % 40), "n":index})
	check(LOOKUP.first_by_name(rows, "item7") == _linear(rows, "item7"), "indexed lookup")
	var builds: int = LOOKUP.index_builds
	for index: int in 30:
		rows.append({"name":"added%d" % (index % 20), "n":100 + index})
		check(LOOKUP.first_by_name(rows, "added%d" % (index % 20)) == _linear(rows, "added%d" % (index % 20)), "lookup after append %d" % index)
		check(LOOKUP.first_by_name(rows, "item%d" % index) == _linear(rows, "item%d" % index), "older record after append %d" % index)
	check(LOOKUP.index_builds == builds, "appends did not rebuild the index: %d" % (LOOKUP.index_builds - builds))
	rows[3] = {"name":"replaced", "n":-1}
	check(LOOKUP.first_by_name(rows, "item3") == _linear(rows, "item3") and LOOKUP.first_by_name(rows, "replaced") == _linear(rows, "replaced"), "a record replaced in place is still found correctly")
	rows.resize(10)
	check(LOOKUP.first_by_name(rows, "added1").is_empty() and LOOKUP.first_by_name(rows, "item9") == _linear(rows, "item9"), "a shortened list is indexed again")
	# Owner lookup on a small catalog, including appended and replaced rows.
	var catalog: Array = [{"name":"a","source_item_class_id":5}, {"name":"b","source":"inven","sourceId":"7"}, {"name":"c","source523_shop_item_id":5},
		{"name":"d · 원본#9","source_item_class_id":9}, {"name":"e","source":CASH.TAG,"source_item_class_id":11}, {"name":"f","source_m_native_item":true,"source_item_class_id":12}]
	for id: int in [5, 7, 9, 11, 12, 13, -1]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "scanned owner %d" % id)
	# The persistent owner index gives the scan's answers.
	CASH._owner_rows = []
	for id: int in [5, 7, 9, 11, 12, 13, -1]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "owner %d" % id)
	catalog.append({"name":"g","source_item_class_id":13})
	catalog.append({"name":"h","source":"inven","sourceId":"5"})
	var owner_builds: int = CASH.owner_index_builds
	for id: int in [5, 13]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "owner after append %d" % id)
	check(CASH.owner_index_builds == owner_builds, "appends extend the owner index")
	catalog[0] = {"name":"a2","source_item_class_id":6}
	check(CASH._exact_owner(catalog, 5) == _scan_owner(catalog, 5), "an indexed owner replaced in place is not returned")
	# A slot replaced in place by a record owning another item (the world's
	# catalog merges) is announced, as for remembered name misses.
	CASH.forget_owner_index()
	for id: int in [5, 6]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "owner after replace %d" % id)
	# A removal followed by an append (same size) rebuilds the index.
	catalog.remove_at(1)
	catalog.append({"name":"i","source_item_class_id":21})
	for id: int in [5, 6, 7, 13, 21]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "owner after removal and append %d" % id)
	catalog.resize(3)
	for id: int in [5, 13, 21]: check(CASH._exact_owner(catalog, id) == _scan_owner(catalog, id), "owner after shrink %d" % id)
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
		HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(int(world.get("item_weight_index_builds")) == 1, "the start built the weight index once: %d" % int(world.get("item_weight_index_builds")))
	check(not bool(world.get("_weight_index_deferred")) and not bool(world.get("_weight_index_pending")), "nothing is left deferred")
	var started: Dictionary = (world.get("item_weight_index") as Dictionary).duplicate(true)
	world.call("_index_item_weights")
	check(world.get("item_weight_index") == started, "the one build equals a fresh full build")
	check(int(world.get("item_weight_index_builds")) == 2, "later requests build immediately")
	var items: Array = world.get("catalog_db").get("아이템", [])
	var compared: int = 0
	CASH._owner_rows = []
	for index: int in range(0, items.size(), maxi(1, items.size() / 400)):
		var row: Dictionary = items[index]
		for field: String in ["source_item_class_id", "source523_shop_item_id"]:
			if row.has(field):
				compared += 1
				check(CASH._exact_owner(items, int(row[field])) == _scan_owner(items, int(row[field])), "live owner %d" % int(row[field]))
	# Records appended after the start (a box's first-seen reward): only their
	# weights are added, the same as a full build.
	var weight_items: Array = world.get("catalog_db")["아이템"]
	var before_catalog: int = weight_items.size()
	var before_db: int = (world.get("item_db") as Array).size()
	var builds_before: int = int(world.get("item_weight_index_builds"))
	var added_a: Dictionary = {"name":"boot-index-test 가","type":"재료","slot":"material","weight":7,"source_weight_origin":"current523_original_estimate"}
	weight_items.append(added_a); (world.get("item_db") as Array).append(added_a.duplicate(true))
	weight_items.append({"name":"boot-index-test 나","type":"소모품","slot":"consumable"})
	world.call("_index_item_weights_appended", before_catalog, before_db)
	var appended: Dictionary = (world.get("item_weight_index") as Dictionary).duplicate(true)
	check(int(world.get("item_weight_index_builds")) == builds_before, "appended records do not rebuild the whole index")
	world.call("_index_item_weights")
	check(world.get("item_weight_index") == appended, "appended weights equal a full build")
	weight_items.resize(before_catalog); (world.get("item_db") as Array).resize(before_db)
	world.call("_index_item_weights")
	_compare_option_weights("--verify-native-weights" in OS.get_cmdline_user_args(), base.is_empty())
	print("BOOT_INDEX_ONCE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty(),"weights":started.size(),"catalog":items.size(),"owners_compared":compared}, not base.is_empty(), "boot indexes over the installed pack catalog")))
	quit(0 if failures.is_empty() else 1)

const BEFORE = preload("res://tests/support/prior_catalog_options.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const REPLAY := "qa_options_weight_replay"

# Independent reproduction of the e235d97d preimage. With no pack, label the
# test archive explicitly. Never substitute this key for a real model.
func _prior_key(inputs: Array, rules: Dictionary, archive: String, templates: String, code: String) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(rules))
	for entries: Array in inputs:
		hash.update(var_to_bytes(entries.size()))
		for entry: Variant in entries:
			hash.update(var_to_bytes(entry))
	return BAKE.key(["world_initial_item_weights.v1", archive, templates, hash.finish().hex_encode(), code])

func _compare_option_weights(native: bool, no_pack: bool) -> void:
	var rules: Dictionary = world._item_weight_rules()
	var code := BAKE.producer_code_key("world_initial_item_weights")
	check(not code.is_empty() and world._weight_code_key() == code, "uses verified producer")
	var archive := "qa-archive"
	var templates := "qa-templates"
	var raw := {"아이템":[]}
	if native:
		# Exercise the raw registration, not only previously normalized records.
		DROPS.register_catalog(DROPS.data(), raw)
		check(raw["아이템"].size() > 10000, "full native catalog present")
		var published: Variant = BAKE._meta_value("world_initial_item_weights")
		var baked: Variant = BAKE.read("world_initial_item_weights", published.key) if published is Dictionary else null
		# The 용옥 joins after the start has built its index (dragon_jade523.gd
		# register), so the baked inputs keep their bytes: the baked index plus
		# that one record, at its original weight, is the live one.
		if baked is Dictionary:
			var jade: String = JADE.key()
			check(not jade.is_empty() and not baked.has(jade), "the 용옥 is no baked input: " + jade)
			baked = (baked as Dictionary).duplicate()
			baked[jade] = int(world.CURRENT523_DEFINITION_ROWS.row("ItemClass", JADE.ITEM).get("Weight", -1))
		check(baked is Dictionary and baked == world.item_weight_index, "installed Main weight generation verified")
		archive = world.CURRENT523_DEFINITION_ROWS.verified_key()
		templates = world.PATCH523_EQUIPMENT.NATIVE_PROJECTION.template_content_key()
		check(not archive.is_empty() and templates.begins_with("content:"), "installed identities")
	elif no_pack:
		# The no-pack path must not treat a test identity as a source.
		check(world._startup_weight_key([[], []], rules).is_empty(), "no pack means no startup key")
	raw["아이템"].append_array([
		{"name":"alias","slot":"material","desc":" 저주 · 일반 · 손상 ", "weight":4, "curse":1},
		{"name":"single","desc":" 레벨 ","sourceOptions":["저주"," +3 "],"bless_state":"CURSED"},
		{"name":"empty","pvp_damage":-2,"indestructible":true}])
	var extra := {"아이템":[{"name":"alias","weight":9,"source_weight_origin":"current523_original_estimate"}]}
	var old_catalog := raw.duplicate(true)
	var old_extra := extra.duplicate(true)
	BEFORE._before_options(old_extra, old_catalog)
	var live_catalog: Dictionary = world.catalog_db
	var live_game: Dictionary = world.game_db
	world.catalog_db = raw
	world.game_db = extra
	world._normalize_option_policies()
	world.catalog_db = live_catalog
	world.game_db = live_game
	var previous := [old_catalog["아이템"], old_extra["아이템"]]
	var current := [raw["아이템"], extra["아이템"]]
	var key := _prior_key(previous, rules, archive, templates, code)
	var next_key: String = world._startup_weight_key(current, rules) if native else _prior_key(current, rules, archive, templates, code)
	check(not key.is_empty() and key == next_key, "old and new ordered entry hashes and producer key")
	var results := [{}, {}]
	var indexed := true
	for mode in range(2):
		for entries: Array in [previous, current][mode]:
			for entry: Variant in entries:
				if not world._weight_index_entry(entry, rules, results[mode]):
					indexed = false
					break
	check(indexed and results[0].get("alias") == 9, "all weights resolved in catalog then item order")
	var matching := var_to_bytes(results[0]) == var_to_bytes(results[1])
	check(matching, "weight model bytes including order")
	BAKE.clear(REPLAY)
	check(BAKE.write(REPLAY, key, results[0]), "old weight cache written")
	var generation := BAKE.data_path(REPLAY)
	var reused := var_to_bytes(BAKE.read(REPLAY, next_key)) == var_to_bytes(results[1])
	check(reused and generation == BAKE.data_path(REPLAY), "verified cache hit without rewrite")
	extra["아이템"][0]["weight"] = 10
	var changed: String = world._startup_weight_key(current, rules) if native else _prior_key(current, rules, archive, templates, code)
	check(not changed.is_empty() and changed != key and BAKE.read(REPLAY, changed) == null, "altered weight is a miss")
	BAKE.clear(REPLAY)
	print("SHOP_LIST_BENCH ", JSON.stringify({"scope":"startup.option_weight_cache","original":native,
		"rows":raw["아이템"].size(),"same_key":key == next_key,"same_bytes":matching,
		"hit":reused,"changed_key":changed != key}))
