extends SceneTree
## The game pack's equipment rules are held packed and opened from a bake
## (packed_rules.gd, pack_store.gd): every reader gets the rows, number types,
## key order and row order of the plain form. Synthetic rules always; with
## TWILIGHT_EQUIPMENT523_PACK also every row of the original ones.
const Store = preload("res://scripts/equipment523/pack_store.gd")
const PACKED = preload("res://scripts/equipment523/packed_rules.gd")
const C = preload("res://scripts/equipment523/rule_rows.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const Smith = preload("res://scripts/equipment523/smith_smelt.gd")
const Alchemy = preload("res://scripts/equipment523/alchemy.gd")
const SetInvoke = preload("res://scripts/equipment523/set_invoke.gd")
const SetEffects = preload("res://scripts/equipment523/set_effects.gd")
const Service = preload("res://scripts/equipment523/service.gd")
const SHARING = preload("res://scripts/resources/kept_table_sharing.gd")
## The readers that ask a large table by column.
const ASKED: Dictionary = {"AlchemyItem":["ItemClassID","RecipeTypeID"],"AlchemyResult":["RecipeTypeID","ServerLimitSetID"],"ItemBlessReinforcementBonus":["ItemBlessReinforcementID","SlotNumber"],"ItemEquipSlot":["ItemClassID"],"ItemBonus":["ItemClassID"],"ItemInvokeReplacementBonus":["ItemInvokeReplacementBonusGroupID"]}
class Equipment extends RefCounted:
	var store: RefCounted
class World extends RefCounted:
	var equipment523 := Equipment.new()
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EQUIPMENT_RULES_PACKED_FAIL: ", label)

func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and var_to_bytes(a) == var_to_bytes(b)

## All rows of a table or map at once: one check, the first difference named.
func all_same(label: String, keys: Array, plain: Callable, packed: Callable) -> void:
	for key: Variant in keys:
		if same(plain.call(key), packed.call(key)): continue
		check(false, label + " " + str(key))
		return
	check(true, label)

func compare(plain: Dictionary, packed: Dictionary, name: String) -> void:
	check(packed.tables.keys() == plain.tables.keys(), name + ": tables in order")
	for key: String in plain:
		if key not in ["tables", "items", "bonuses", "bindings", "_indexes", "_equipment523_set_cache"]: check(same(plain[key], packed[key]), name + ": " + key)
	for table: String in plain.tables:
		check(same(C.rows(plain, table), C.rows(packed, table)), name + ": every row of " + table)
		var ids: Array = [-1, 0, 2147483648, 4294967297]
		for row: Dictionary in plain.tables[table]:
			if row.has("ID"): ids.append_array([int(row.ID), int(row.ID) + 1])
		all_same(name + ": find in " + table, ids, func(id: int) -> Dictionary: return C.PLAIN.find(plain, table, id), func(id: int) -> Dictionary: return C.find(packed, table, id))
	for part: String in ["items", "bonuses"]:
		var ids: Array = [-1, 0, 2147483648, 4294967297]
		for key: String in plain[part]: ids.append_array([int(key), int(key) + 1])
		var read: Callable = C.item if part == "items" else C.bonus
		all_same(name + ": " + part, ids, func(id: int) -> Dictionary: return read.call(plain, id), func(id: int) -> Dictionary: return read.call(packed, id))
		if packed[part] is PACKED.Kept:
			var order: PackedStringArray = []
			order.resize(packed[part].packed.size())
			for at: int in order.size(): order[packed[part].packed._place[at]] = str(packed[part].packed._ids[at])
			check(Array(order) == plain[part].keys(), name + ": order of " + part)
			check(packed[part].kept.size() <= PACKED.Kept.LIMIT, name + ": bounded " + part)
			check(packed[part].size() == plain[part].size(), name + ": count of " + part)
			var id: int = int(plain[part].keys()[0])
			check(is_same(read.call(packed, id), read.call(packed, id)), name + ": what was read stays the same row in " + part)
			check(C.item_view(packed, id).items.size() == 1 and same(C.PLAIN.item(C.item_view(packed, id), id), C.PLAIN.item(plain, id)), name + ": view for the native catalog")
	all_same(name + ": bindings", plain.bindings.keys() + ["", "m523:item:", "m523:item:0", "m523:item:01", "m508:item:27", "m523:item:4294967297"], func(key: String) -> Variant: return C.binding(plain, key), func(key: String) -> Variant: return C.binding(packed, key))
	for table: String in ASKED:
		var fields: Array = ASKED[table]
		var wanted: Dictionary = {}
		for row: Dictionary in C.PLAIN.rows(plain, table): wanted.get_or_add(fields.map(func(field: String) -> int: return int(row[field])), []).append(row)
		wanted[fields.map(func(_field: String) -> int: return 987654321)] = []
		var ask := func(values: Array) -> Array:
			var equal: Dictionary = {}
			for at: int in fields.size(): equal[fields[at]] = values[at]
			return C.matching(packed, table, equal)
		if packed.tables[table] is PACKED.Columns: all_same(name + ": asked rows of " + table, wanted.keys(), func(values: Array) -> Array: return wanted[values], ask)
	for score: int in [0, 1, 40, 500, 99999]:
		var fits: Array = C.PLAIN.rows(plain, "AlchemyResult").filter(func(row: Dictionary) -> bool: return int(row.RecipeTypeID) == 63 and int(row.ServerLimitSetID) == 0 and int(row.PriceLow) <= score and int(row.PriceHigh) >= score)
		check(same(fits, C.matching(packed, "AlchemyResult", {"RecipeTypeID": 63, "ServerLimitSetID": 0}, {"PriceLow": score}, {"PriceHigh": score})), name + ": results of an evaluation of %d" % score)

## The rules themselves ask both forms the same: quotes, rolls and sets.
func outcomes(plain: Dictionary, packed: Dictionary, policy: Dictionary, name: String) -> void:
	var gear: Dictionary = {}
	for row: Dictionary in C.PLAIN.rows(plain, "ItemEquipSlot"): gear[int(row.ItemClassID)] = true
	var materials: Dictionary = {}
	for row: Dictionary in C.PLAIN.rows(plain, "ItemBonus"):
		if str(C.PLAIN.bonus(plain, int(row.BonusID)).get("name", "")) in ["ScrollElementalSmith", "SpiritSmelt"]: materials[int(row.ItemClassID)] = "elemental_smith" if str(C.PLAIN.bonus(plain, int(row.BonusID)).name) == "ScrollElementalSmith" else "spirit_smelt"
	for id: String in plain.items:
		if int(plain.items[id].raw.get("CategoryID", 0)) == 151 and materials.size() < 60: materials[int(id)] = "bless_reinforcement"
	materials[289162] = "smelt"
	var picked: Array = gear.keys()
	picked = picked.filter(func(id: int) -> bool: return picked.find(id) % maxi(1, picked.size() / 60) == 0)
	for row: Dictionary in C.PLAIN.rows(plain, "ItemSmeltEntity").slice(0, 10) + C.PLAIN.rows(plain, "ItemSpiritSmeltEntity"): picked.append(int(row.ItemClassID))
	var seen: Dictionary = {"ok": 0, "no": 0}
	var equal: bool = true
	for source: int in picked:
		for material: int in materials:
			var kind: String = materials[material]
			var target: Dictionary = {"source_id":source,"instance_id":"a","level":9,"bless_code":2,"element_type":1,"element_level":5}
			var context: Dictionary = {"target":target,"materials":[{"source_id":material,"bless_code":1}],"policy":policy,"now_unix":1}
			var answers: Array = []
			for pack: Dictionary in [plain, packed]:
				var q: Dictionary = Smith.quote(pack, {"kind":kind,"target_id":"a"}, context)
				var rng := RandomNumberGenerator.new()
				rng.seed = source * 31 + material
				var rolled: Dictionary = Smith.roll(pack, q, rng)
				answers.append([q, rolled, Smith.active_effects(pack, target, kind, rolled.get("state", {}), 1, policy), rng.state])
			seen["ok" if answers[0][1].get("ok", false) else "no"] += 1
			equal = equal and same(answers[0], answers[1])
	check(equal and (seen.ok > 0 or name == "synthetic"), name + ": smithing, blessing and smelting quote, roll and take effect the same %s" % seen)
	var counts: Dictionary = {"ok": 0, "no": 0}
	equal = true
	var usable: Dictionary = {}
	for row: Dictionary in C.PLAIN.rows(plain, "AlchemyItem"): usable[int(row.ItemClassID)] = true
	var ids: Array = usable.keys()
	var draw := RandomNumberGenerator.new()
	draw.seed = 7
	for turn: int in mini(40, ids.size() * 2):
		var chosen: Array = []
		for at: int in 4: chosen.append({"instance_id":str(at),"source_id":ids[draw.randi_range(0, ids.size() - 1)],"bless_code":1})
		for recipe: int in [63, 113]:
			var answers: Array = []
			for pack: Dictionary in [plain, packed]:
				var q: Dictionary = Alchemy.quote(pack, {"kind":"alchemy","recipe_type":recipe,"material_ids":["0","1","2","3"]}, {"player_level":90,"materials":chosen,"policy":policy})
				var rng := RandomNumberGenerator.new()
				rng.seed = turn
				answers.append([q, Alchemy.roll(pack, q, rng), rng.state])
			counts["ok" if answers[0][1].get("ok", false) else "no"] += 1
			equal = equal and same(answers[0], answers[1])
	check(equal and (counts.ok > 0 or name == "synthetic"), name + ": alchemy quotes and rolls the same %s" % counts)
	equal = true
	var members: Dictionary = {}
	for row: Dictionary in C.PLAIN.rows(plain, "ItemForItemSet"): members.get_or_add(int(row.ItemSetID), []).append({"source_id":int(row.ItemClassID),"instance_id":str(int(row.ItemClassID)),"equipped":true})
	for set_id: int in members:
		equal = equal and same(SetEffects.resolve(plain, members[set_id], policy), SetEffects.resolve(packed, members[set_id], policy)) and same(SetInvoke.equipped(plain, members[set_id], policy), SetInvoke.equipped(packed, members[set_id], policy))
	check(equal and packed.has("_equipment523_set_cache") == not members.is_empty(), name + ": %d sets give the same records" % members.size())
	equal = true
	var invokes: int = 0
	for row: Dictionary in C.PLAIN.rows(plain, "ItemBonus"):
		var source: String = str(int(row.ItemClassID))
		if C.PLAIN.bonus(plain, int(row.BonusID)).get("name") != "ItemInvokeReplacementID": continue
		var replacement: int = SetInvoke.replacement_id(plain, source)
		equal = equal and SetInvoke.replacement_id(packed, source) == replacement and same(SetInvoke.slot_options(plain, {"source_id":source}), SetInvoke.slot_options(packed, {"source_id":source}))
		var slots: Dictionary = SetInvoke.slots(plain, replacement)
		for slot: String in slots:
			for choice: Dictionary in slots[slot]:
				var state: Dictionary = {"schema":"equipment523-invoke-v1","replacement_id":replacement,"source_id":int(source),"target_id":"a","source_sha256":plain.source_sha256,"slots":{slot:{"group_id":int(choice.ItemInvokeReplacementBonusGroupID),"entity_id":int(choice.ID)}}}
				var target: Dictionary = {"source_id":int(source),"instance_id":"a","level":7,"bless_code":1,"state":{"invoke_replacement":state}}
				var effects: Array = SetInvoke.effects(plain, target, policy)
				invokes += effects.size()
				equal = equal and same(effects, SetInvoke.effects(packed, target, policy))
				for effect: Dictionary in effects: equal = equal and same(SetInvoke.spell_contract(plain, effect.option, policy), SetInvoke.spell_contract(packed, effect.option, policy))
	check(equal and (invokes > 0 or name == "synthetic"), name + ": %d invokes" % invokes)
	print("equipment rules ", name, ": processing ", seen, ", alchemy ", counts, ", sets ", members.size(), ", invokes ", invokes)

func write(path: String, value: Variant) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value, "", false, true))
	file.close()
	return FileAccess.get_sha256(path)

## Made-up rules of the original's table sizes (validate() counts them).
func synthetic() -> Dictionary:
	var tables: Dictionary = {}
	var sizes: Dictionary = {"ElementalSmith":114,"ElementalSmithProbability":456,"ElementalSmithBonus":98,"ItemBlessReinforcement":94,"ItemBlessReinforcementBonus":1980,"ItemSmelt":12,"ItemSmeltBonus":311,"ItemSpiritSmeltEntity":16,"AlchemyItem":1152,"AlchemyResult":7246,"ItemSet":47,"ItemForItemSet":219,"ItemSetBonus":228,"ItemInvokeReplacement":18,"ItemInvokeReplacementEntityView":330,"ItemInvokeReplacementBonus":974}
	for table: String in sizes:
		tables[table] = []
		for at: int in int(sizes[table]): tables[table].append({"ID":at + 1,"Name":"가상 %d" % at})
	for at: int in 7246: tables.AlchemyResult[at] = {"ID":9000 - at,"RecipeTypeID":63 if at % 3 else 113,"ServerLimitSetID":at % 2,"PriceLow":at % 500,"PriceHigh":at % 500 + 40,"ItemClassID":at % 40 + 1,"Amount":1,"Probability":5,"IsTest":at % 5 == 0}
	for at: int in 1152: tables.AlchemyItem[at] = {"ID":at,"ItemClassID":at % 300,"RecipeTypeID":63,"BasePrice":-at,"IsRecipeItem":false}
	for at: int in 1980: tables.ItemBlessReinforcementBonus[at] = {"ID":at + 1,"ItemBlessReinforcementID":at / 20,"SlotNumber":at % 3,"BonusID":at}
	for at: int in 974: tables.ItemInvokeReplacementBonus[at] = {"ID":at + 1,"ItemInvokeReplacementBonusGroupID":at % 30,"BonusID":at}
	for at: int in 219: tables.ItemForItemSet[at] = {"ID":at + 1,"ItemSetID":at % 47 + 1,"ItemClassID":at % 400 + 1}
	for at: int in 16: tables.ItemSpiritSmeltEntity[at] = {"ID":at + 1,"ItemClassID":at + 1,"ItemSmeltID":1,"BlessCode":0}
	tables.ItemEquipSlot = []; tables.ItemBonus = []; tables.ItemClass = []; tables.Bonus = []; tables.Empty = []
	var items: Dictionary = {}; var bonuses: Dictionary = {}; var bindings: Dictionary = {}
	for at: int in 400:
		# A table with the same ID twice, one that does not fit (a fraction).
		tables.ItemEquipSlot.append({"ItemClassID":at / 2,"EquipSlotID":at % 7})
		tables.ItemBonus.append({"ID":at / 2,"ItemClassID":at % 50,"BonusID":at + 1,"IsPossession":at % 2 == 0})
		tables.ItemClass.append({"ID":at + 1,"Name":"물건","Weight":at + 0.5})
		tables.Bonus.append({"ID":at + 1,"Value":at if at else 2147483648})
		items[str(400 - at)] = {"raw":{"ID":400 - at,"Name":"물건","TestItem":false},"name":"물건 %d" % at,"names":["가","나"]}
		bonuses[str(at + 1)] = {"raw":{"ID":at + 1,"Value":at * 1.5},"type":{"Name":"None"},"name":"None","record":{"ac":at},"supported":true}
		bindings["m523:item:%d" % (at * 3)] = {"source_id":at,"name":"물건 %d" % at}
	return {"schema":C.SCHEMA,"source_sha256":C.SOURCE_SHA,"tables":tables,"items":items,"bonuses":bonuses,"bindings":bindings,"audit":{"scope":"가상"}}

func stores(folder: String, rules_sha: String, effects_sha: String, name: String) -> Array:
	Store.packed_enabled = false
	var plain = Store.new()
	check(plain.load_game_pack(folder, rules_sha, effects_sha).get("ok", false) and plain.pack.items is Dictionary, name + ": plain form")
	Store.packed_enabled = true
	var key: String = Store._packed_key(rules_sha, effects_sha)
	check(key.length() == 64 and not BAKE.present(Store.PACKED_BAKE, key), name + ": no bake yet")
	var cold = Store.new()
	check(cold.load_game_pack(folder, rules_sha, effects_sha).get("ok", false) and cold.pack.items is PACKED.Kept and BAKE.present(Store.PACKED_BAKE, key), name + ": the first start writes the bake")
	var warm = Store.new()
	check(warm._load_packed(folder + "/rules.json", rules_sha, folder + "/effects.json", effects_sha) and warm.pack.items is PACKED.Kept, name + ": a later start opens it")
	for field: String in ["sha256", "effects_sha256", "status"]: check(warm.get(field) == plain.get(field) and cold.get(field) == plain.get(field), name + ": same " + field)
	check(warm._base.is_empty() and same(warm.base_pack, plain.base_pack), name + ": the rules without the effects are read from their file")
	return [plain, cold, warm]

func run() -> void:
	var folder: String = "user://packed_rules"
	DirAccess.make_dir_recursive_absolute(folder)
	var policy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment523/policy.json"))
	var rules_sha: String = write(folder + "/rules.json", synthetic())
	var extension: Dictionary = {"schema":Store.EFFECT_SCHEMA,"base_sha256":rules_sha,"source_sha256":C.SOURCE_SHA,"tables":{"Bonus":[{"ID":900,"Value":3}],"BuffClass":[{"ID":1,"Name":"가상"}]},"bonuses":{"900":{"raw":{"ID":900,"Value":3},"type":{"Name":"None"},"name":"None","record":{},"supported":false}},"audit":{"scope":"가상"}}
	var effects_sha: String = write(folder + "/effects.json", extension)
	var made: Array = stores(folder, rules_sha, effects_sha, "synthetic")
	for store: RefCounted in made.slice(1): compare(made[0].pack, store.pack, "synthetic")
	check(made[2].pack.tables.AlchemyResult is PACKED.Columns and made[2].pack.tables.ItemClass is Array and made[2].pack.tables.Bonus is Array and made[2].pack.bindings is PACKED.Bindings, "what would not read back exactly stays plain")
	outcomes(made[0].pack, made[2].pack, policy, "synthetic")
	check(C.PACKED.Columns.of([{"ID":1.0,"A":-0.0}]) == null and C.PACKED.Columns.of([{"ID":1.0,"A":1.0}, {"A":1.0,"ID":1.0}]) == null and C.PACKED.Columns.of([{"ID":1.0}, {"ID":1}]) == null and C.PACKED.Columns.of([{"ID":1.0,"A":[]}]) == null, "signs, key order and number types are never changed")
	var world := World.new()
	world.equipment523.store = made[2]
	SHARING.reset()
	for turn: int in 20000:
		if not SHARING.step(world): break
	check(not SHARING.step(world) and made[2].pack.items is PACKED.Kept, "sharing of kept tables ends and leaves packed rows alone")
	SHARING.reset()
	compare(made[0].pack, made[2].pack, "synthetic after sharing")
	# Different files, a damaged or a foreign bake: the full load.
	var key: String = Store._packed_key(rules_sha, effects_sha)
	check(key != Store._packed_key(effects_sha, rules_sha) and key != Store._packed_key(rules_sha, rules_sha), "both files name the bake")
	var load_packed := func() -> bool: return Store.new()._load_packed(folder + "/rules.json", rules_sha, folder + "/effects.json", effects_sha)
	BAKE.write(Store.PACKED_BAKE, key.reverse(), {"rules":{}})
	check(not load_packed.call(), "a bake of other rules is not opened")
	for foreign: Variant in [7, {}, {"rules":{"tables":{}},"columns":{},"kept":{},"bindings":[]}, {"rules":{"tables":{},"bindings":{},"items":null,"bonuses":{}},"columns":{},"kept":{"items":[1, 2]},"bindings":[]}]:
		BAKE.write(Store.PACKED_BAKE, key, foreign)
		check(not load_packed.call(), "a bake that is no rules is not opened: " + str(foreign).left(40))
	var again = Store.new()
	check(again.load_game_pack(folder, rules_sha, effects_sha).get("ok", false) and load_packed.call(), "and is replaced by the full load")
	var data: String = BAKE.data_path(Store.PACKED_BAKE)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(data)
	bytes[bytes.size() / 2] ^= 255
	var file := FileAccess.open(data, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	check(not load_packed.call(), "a damaged bake is not opened")
	again = Store.new()
	check(again.load_game_pack(folder, rules_sha, effects_sha).get("ok", false) and same(C.rows(again.pack, "AlchemyResult"), C.rows(made[0].pack, "AlchemyResult")) and load_packed.call(), "and is replaced as well")
	write(folder + "/effects.json", {"changed":true})
	again = Store.new()
	check(not load_packed.call() and again.load_game_pack(folder, rules_sha, effects_sha).get("ok", false) and again.effects_sha256.is_empty() and again.pack.items is Dictionary and not again.pack.has("equipment523_effect_audit"), "changed effects: the rules alone, as before")
	write(folder + "/rules.json", {"changed":true})
	check(not load_packed.call() and not Store.new().load_game_pack(folder, rules_sha, effects_sha).get("ok", false), "changed rules are refused though a bake exists")
	# The installed original, and a second world on the same bake.
	var original: String = OS.get_environment(Store.GAME_PACK_ENV)
	if not original.is_empty() and FileAccess.file_exists(original + "/effects.json"):
		made = stores(original, Store.GAME_PACK_RULES_SHA256, Store.GAME_PACK_EFFECTS_SHA256, "original")
		for table: String in PACKED.TABLES: check(made[2].pack.tables[table] is PACKED.Columns, "original: packed " + table)
		for store: RefCounted in made.slice(1): compare(made[0].pack, store.pack, "original")
		outcomes(made[0].pack, made[2].pack, policy, "original")
		var first = Service.new()
		var second = Service.new()
		for service: RefCounted in [first, second]: check(service.startup(null).get("ok", false) and service.store.pack.items is PACKED.Kept and service.compact_smelt_rules.is_empty(), "a world starts from the bake")
		check(not is_same(first.store.pack, second.store.pack) and same(C.item(first.store.pack, 27), C.item(second.store.pack, 27)) and first._set_sources() == second._set_sources() and first.store.pack.has("_indexes"), "a second world reads its own copy")
	print("EQUIPMENT_RULES_PACKED_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
