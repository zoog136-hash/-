extends SceneTree
## The big original tables keep one text per key name and one row per equal row
## (kept_table_sharing.gd): same content, order and Dictionaries, less memory,
## a small part each frame.
const KEPT = preload("res://scripts/resources/kept_table_sharing.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DUNGEONS = preload("res://scripts/dungeons/source_dungeon_runtime.gd")
const GUARDIANS = preload("res://scripts/growth/guardian_source.gd")
const SYMBOLS = preload("res://scripts/growth/symbol_source523.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
class Holder extends RefCounted:
	var recipes: Dictionary = {}
	var data: Dictionary = {}
	var quests: Dictionary = {}
class Titles extends RefCounted:
	var source: Holder
class Store extends RefCounted:
	var pack: Dictionary = {}
class Equipment extends RefCounted:
	var store := Store.new()
class Hud extends RefCounted:
	var job_skills: Array[Dictionary] = []
class World extends Node:
	var hud: Hud
	var patch523_equipment: Holder
	var titles: Titles
	var equipment523: Equipment
	var quest_service: Variant = null
	var growth: Growth
	var source_dungeons: Variant = null
class Growth extends RefCounted:
	var guardian_source: Variant = null
	var source523: Variant = null
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("KEPT_TABLE_SHARING_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func table(rows: int) -> Dictionary:
	var result: Dictionary = {}
	for id: int in rows:
		result["row:%d" % id] = {"SourceItemClassID": id, "Name": "이름 %d" % id, "Materials": [{"ItemClassID": id % 7, "Amount": 1.0}, {"ItemClassID": 3, "Amount": 2.0}],
			"Result": {"ItemClassID": 5, "Rates": {"Success": 100, "Failure": 0}}, "Empty": {}, "None": null}
	result["long"] = {"Parts": range(700).map(func(index: int) -> Dictionary: return {"PartID": index, "Same": {"KindOfPart": 1}})}
	# As it comes from a bake or a file: every text and row is its own.
	return bytes_to_var(var_to_bytes(result))

func made(rows: int) -> World:
	var world := World.new()
	world.patch523_equipment = Holder.new()
	world.patch523_equipment.recipes = table(rows)
	world.patch523_equipment.data = {"items": table(rows), "typed": {"numbers": [1, 2, 3] as Array[int]}, 5: {"Numbered": true}}
	world.titles = Titles.new()
	world.titles.source = Holder.new()
	var locked: Dictionary = table(3)
	for key: String in locked: locked[key].make_read_only()
	world.titles.source.quests = locked
	world.equipment523 = Equipment.new()
	world.equipment523.store.pack = {"tables": {"ItemBonus": table(40).values()}, "bonuses": table(40), "_equipment523_set_cache": table(2)}
	world.hud = Hud.new()
	world.hud.job_skills.assign(table(600).values())
	return world

func finish(world: World, budget: int = 1000) -> int:
	var turns: int = 0
	while KEPT.step(world, budget): turns += 1
	return turns

func run() -> void:
	KEPT.reset()
	LINKS.reset_shared()
	var world: World = made(2000)
	var held: Holder = world.patch523_equipment
	var before: Array = [var_to_bytes(held.recipes), var_to_bytes(held.data), var_to_bytes(world.titles.source.quests)]
	var row: Dictionary = held.recipes["row:7"]
	var item: Dictionary = held.data["items"]["row:7"]
	var result: Dictionary = item.Result
	var ruled: PackedByteArray = var_to_bytes(world.equipment523.store.pack)
	var ruled_row: Dictionary = world.equipment523.store.pack.tables.ItemBonus[7]
	var skills: Array[Dictionary] = world.hud.job_skills
	var skill_bytes: PackedByteArray = var_to_bytes(skills)
	var skill: Dictionary = skills[599]
	var memory: int = OS.get_static_memory_usage()
	var turns: int = finish(world)
	var saved: int = memory - OS.get_static_memory_usage()
	check(before == [var_to_bytes(held.recipes), var_to_bytes(held.data), var_to_bytes(world.titles.source.quests)], "values, types and their order stay")
	check(is_same(held.recipes["row:7"], row) and is_same(held.data["items"]["row:7"], item) and is_same(item.Result, result), "a table's rows stay the same Dictionaries; other parts too where nothing is shared")
	check(is_same(held.recipes["row:7"].Result, held.recipes["row:8"].Result) and not is_same(held.data["items"]["row:7"].Result, held.data["items"]["row:8"].Result), "equal parts are one only in the tables nobody writes to")
	check(is_same(held.recipes["long"].Parts[0].Same, held.recipes["long"].Parts[699].Same) and is_same(held.data["items"]["row:1"], held.data["items"]["row:1"]), "a long part is shared piece by piece")
	check(not is_same(held.recipes["row:7"].Empty, held.recipes["row:8"].Empty), "empty ones are not shared")
	check(world.titles.source.quests["row:1"].is_read_only(), "locked rows are left alone")
	var rules: Dictionary = world.equipment523.store.pack
	check(var_to_bytes(rules) == ruled and is_same(rules.tables.ItemBonus[7], ruled_row) and is_same(rules.tables.ItemBonus[7].Result, rules.bonuses["row:8"].Result), "the equipment rules share equal parts, their rows stay")
	check(not is_same(rules._equipment523_set_cache["row:0"].Result, rules._equipment523_set_cache["row:1"].Result), "what the runtime writes into the rules is left alone")
	check(is_same(world.hud.job_skills, skills) and skills.is_typed() and var_to_bytes(skills) == skill_bytes, "a list of rows keeps itself, its type and its values")
	check(is_same(skills[599], skill) and not is_same(skills[599], skills[598]) and is_same(skill.Result, skills[598].Result), "its rows stay, their equal parts are shared")
	item["Written"] = 1
	check(not held.data["items"]["row:8"].has("Written"), "a write stays in its row")
	check(saved > 1500000, "less memory: %d KB" % (saved / 1024))
	check(turns > 3, "a part each frame: %d" % turns)
	check(KEPT._stack.is_empty() and KEPT._rows.is_empty() and KEPT._equal.is_empty() and KEPT._names.is_empty(), "nothing is held afterwards")
	check(not KEPT.step(world), "and it is over")
	lands(world)
	at_once()
	on_the_loading_path()
	budgets()
	opened_in_play()
	var originals: bool = original_tables()
	# The list is taken at all: alone in its world, it uses less.
	var only: World = World.new()
	only.hud = Hud.new()
	only.hud.job_skills.assign(table(600).values())
	memory = OS.get_static_memory_usage()
	finish(only)
	var saved_skills: int = memory - OS.get_static_memory_usage()
	check(saved_skills > 200000, "a list of rows is shared as well: %d KB" % (saved_skills / 1024))
	only.free()
	# A new game world has tables of its own.
	var next: World = made(20)
	KEPT.step(next, 0)
	check(KEPT._rows.size() == 5, "the next world's tables are taken: %d" % KEPT._rows.size())
	finish(next)
	check(is_same(next.patch523_equipment.recipes["row:1"].Result, next.patch523_equipment.recipes["row:2"].Result), "and shared")
	# A budget that ends with the very last piece: a turn does one piece here.
	var slow: World = made(20)
	finish(slow, 1)
	check(KEPT._stack.is_empty() and KEPT._rows.is_empty() and KEPT._equal.is_empty() and KEPT._names.is_empty(), "nothing is held when the budget ends with the work")
	slow.free()
	KEPT.reset()
	LINKS.reset_shared()
	world.free()
	next.free()
	print("KEPT_TABLE_SHARING_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "saved_kb": saved / 1024, "turns": turns}, originals, "the original dungeon, guardian and symbol tables")))
	quit(0 if failures.is_empty() else 1)

## A Land read later is taken once, and again when it is read again.
func lands(world: World) -> void:
	for turn: int in 2:
		var land: RefCounted = LINKS.new()
		land.shard = {"territories": [{"TerritoryName": "a"}, {"TerritoryName": "b"}]}
		var bytes: PackedByteArray = var_to_bytes(land.shard)
		LINKS._shared_lands["land"] = land
		check(finish(world) >= 0 and KEPT._read.get("land") == land.get_instance_id() and var_to_bytes(land.shard) == bytes, "a Land just read: %d" % turn)
		check(not KEPT._add_land(), "once")

## Every value and type, in order: var_to_bytes() tells an int from a float and a
## String from a StringName, the walk adds which containers are typed or locked.
func picture(value: Variant) -> Array:
	var result: Array = [var_to_bytes(value)]
	var stack: Array = [value]
	while not stack.is_empty():
		var part: Variant = stack.pop_back()
		if not (part is Dictionary or part is Array): continue
		result.append([typeof(part), part.size(), part.is_typed(), part.is_read_only()])
		stack.append_array(part.values() if part is Dictionary else part)
	return result

## All Dictionaries and Arrays of a value, to see that they are the same later.
func containers(value: Variant) -> Array:
	var result: Array = []
	var stack: Array = [value]
	while not stack.is_empty():
		var part: Variant = stack.pop_back()
		if not (part is Dictionary or part is Array): continue
		result.append(part)
		stack.append_array(part.values() if part is Dictionary else part)
	return result

func same_containers(before: Array, value: Variant) -> bool:
	var after: Array = containers(value)
	if before.size() != after.size(): return false
	for index: int in before.size():
		if not is_same(before[index], after[index]): return false
	return true

## The walk without a budget: nothing but memory changes.
func at_once() -> void:
	var odd: Dictionary = {"rows": table(300), "numbers": {1: "같은 글", 2: "같은 글", 3: {"a": 1, "b": 1.0, "c": true}},
		"mixed": {"a": 1, 7: "b", &"c": "d", "e": null}, "names": {&"a": 1, "b": 2}, "texts": ["같은 글", "같은 글", "", 5, 5.0, &"이름"],
		"typed": ["x", "y"] as Array[String], "flags": [1, 2] as Array[int], "packed": PackedStringArray(["p", "q"]),
		"long_text": "가".repeat(3000), "long_table": {}, "none": {}, "empty": []}
	var typed: Dictionary[String, int] = {"one": 1, "two": 2}
	odd["typed_table"] = typed
	for id: int in KEPT.LARGE + 50: odd.long_table["id%d" % id] = {"Name": "같은 글", "ID": id}
	var locked: Dictionary = {"Name": "잠긴 글", "Part": {"Name": "같은 글"}, "List": ["잠긴 글"]}
	locked.List.make_read_only()
	locked.make_read_only()
	odd["locked"] = locked
	var before: Array = picture(odd)
	var held: Array = containers(odd)
	for texts: bool in [false, true, true]:
		KEPT.share_keys_now(odd, {}, texts)
		check(picture(odd) == before and same_containers(held, odd), "every value, type, order and container stays (texts %s)" % texts)
	# Two rows with equal keys keep their own values, and a String key beside
	# an equal StringName key keeps its type.
	var twins: Array = [{"a": 1, "b": "x"}, {"a": 2, "b": "y"}, {&"a": 3, "b": "x"}, {"b": "x", "a": 4}]
	var twin_bytes: PackedByteArray = var_to_bytes(twins)
	KEPT.share_keys_now(twins, {}, true)
	check(var_to_bytes(twins) == twin_bytes, "rows of one shape keep their values, other shapes their keys")
	twins[0]["a"] = 9; twins[0]["new"] = 1
	check(twins[1] == {"a": 2, "b": "y"}, "a write stays in its row")
	# Less memory: keys alone, then the texts as well.
	var names: Dictionary = {}
	var fresh: Dictionary = {}
	for id: int in 4000: fresh[id] = {"SourceItemClassID": id, "Status": "UNKNOWN", "Sentence": "아직 확인되지 않은 원본 효과입니다"}
	fresh = bytes_to_var(var_to_bytes(fresh))
	var memory: int = OS.get_static_memory_usage()
	KEPT.share_keys_now(fresh, names)
	var keys: int = memory - OS.get_static_memory_usage()
	memory = OS.get_static_memory_usage()
	KEPT.share_keys_now(fresh, names, true)
	var texts: int = memory - OS.get_static_memory_usage()
	check(keys > 800000 and texts > 600000, "both are less memory: keys %d KB, texts %d KB" % [keys / 1024, texts / 1024])
	check(names.size() == 3, "one text for each key name: %d" % names.size())

## Start-up shares a table where it has read it; the pass leaves it out then.
func on_the_loading_path() -> void:
	KEPT.reset()
	LINKS.reset_shared()
	var world: World = made(400)
	var held: Holder = world.patch523_equipment
	var before: Array = [picture(held.data), picture(held.recipes)]
	KEPT.share_now(world, "patch523_equipment/data")
	KEPT.share_now(world, "patch523_equipment/recipes")
	KEPT.share_now(world, "patch523_equipment/nothing")
	KEPT.share_now(world, "quest_service/index")
	check(before == [picture(held.data), picture(held.recipes)] and KEPT._done.size() == 2, "the tables stay as they were, a missing one is nothing")
	LINKS._shared_conditions["conditions"] = {"tables": {"LandAttribute": [{"ID": 1, "Name": "a"}, {"ID": 2, "Name": "a"}]}}
	var conditions: Array = picture(LINKS._shared_conditions)
	KEPT.step(world, 0)
	check(not KEPT._stack.any(func(part: Variant) -> bool: return is_same(part, held.data)), "the pass does not walk the table again")
	check(KEPT._rows.any(func(row: Array) -> bool: return is_same(row[0], held.recipes) and row[3] == false), "only its equal rows are left to share")
	finish(world)
	check(before == [picture(held.data), picture(held.recipes)], "values, types and their order stay")
	check(picture(LINKS._shared_conditions) == conditions and KEPT._read.has("conditions") and not KEPT._add_land(), "the pass has done the condition rows")
	check(is_same(held.recipes["row:7"].Result, held.recipes["row:8"].Result), "equal rows are still shared")
	# The end of a world forgets its tables, not the Lands that outlive it.
	KEPT.reset(true)
	check(KEPT._done.is_empty() and KEPT._names.is_empty() and KEPT._read.has("conditions"), "the Lands stay done")
	KEPT._stack.append({})
	KEPT.reset(true)
	check(KEPT._read.is_empty() and KEPT._stack.is_empty(), "unfinished work is taken again")
	# The switch: everything is left to the pass.
	KEPT.early_enabled = false
	var late: World = made(20)
	KEPT.share_now(late, "patch523_equipment/data")
	KEPT.early_enabled = true
	check(KEPT._done.is_empty() and KEPT._read.is_empty(), "switched off, nothing is done early")
	KEPT.step(late, 0)
	check(KEPT._stack.any(func(part: Variant) -> bool: return is_same(part, late.patch523_equipment.data)), "and the pass takes the table")
	finish(late)
	late.free()
	KEPT.reset()
	world.free()
	# A table behind a getter that loads (the dungeon model) is not read for this.
	var idle: World = World.new()
	idle.source_dungeons = DUNGEONS.new()
	idle.source_dungeons._released = true
	KEPT.share_now(idle, "source_dungeons/_data", false)
	check(idle.source_dungeons._released and KEPT._done.is_empty(), "a released model stays released")
	idle.free()
	KEPT.reset()
	LINKS.reset_shared()

## A frame's share: 1 ms, more in frames that only wait, a twentieth of slow ones.
func budgets() -> void:
	var limit: int = Engine.max_fps
	var scale: float = Engine.time_scale
	KEPT._spare = 0
	Engine.max_fps = 60
	check(KEPT.budget(1.0 / 60.0) == 1250 and KEPT.budget(1.0 / 60.0) == 1500, "a little more in every frame that reaches the limit")
	for turn: int in 40: KEPT.budget(1.0 / 60.0)
	check(KEPT.budget(1.0 / 60.0) == 4000, "never over 4 ms")
	check(KEPT.budget(1.0 / 30.0) == 1666 and KEPT.budget(1.0 / 55.0) == 1000, "a late frame takes it back")
	check(KEPT.budget(0.5) == 2000, "a long frame does not ask for more than 2 ms")
	Engine.time_scale = 0.5
	check(KEPT.budget(1.0 / 120.0) == 1250, "slow motion is not a fast frame")
	Engine.time_scale = scale
	Engine.max_fps = 0
	KEPT._spare = 0
	check(KEPT.budget(1.0 / 200.0) == 1000, "without a limit nothing is known to spare")
	Engine.max_fps = limit

## What is opened later: the SP2 manifest, the original index and
## item templates, each once.
func opened_in_play() -> void:
	KEPT.reset()
	var manifests: Script = load("res://scripts/resources/reference_sp2_manifest_index.gd")
	var kept: Array = [manifests._shared, DEFINITIONS._metadata, FIELDS._cache, FIELDS._order]
	var manifest: RefCounted = manifests.new()
	manifest.top = {"schema": 1, "static_pictures": table(30), "excluded_source_actors": table(30)}
	manifests._shared = {"sha": manifest}
	DEFINITIONS._metadata = table(30)
	FIELDS._cache = {"1": table(3), "2": table(3)}
	FIELDS._order = ["1", "2"] as Array[String]
	var all: Array = [manifest.top, DEFINITIONS._metadata, FIELDS._cache]
	var before: Array = picture(all)
	var held: Array = containers(all)
	var world: World = World.new()
	var memory: int = OS.get_static_memory_usage()
	finish(world)
	check(KEPT._opened.has("sha") and KEPT._index_done and KEPT._template_done.is_empty(), "all are taken, the templates wait until no more are read")
	check(KEPT._look_in > 0, "the next look is some frames away")
	for turn: int in KEPT.LOOK + 2: finish(world)
	check(KEPT._template_done == "2", "then the templates")
	check(memory - OS.get_static_memory_usage() > 20000, "less memory: %d" % (memory - OS.get_static_memory_usage()))
	check(picture(all) == before and same_containers(held, all), "the same rows with the same content and order")
	KEPT._look_in = 0
	check(not KEPT._add_opened(), "nothing is taken twice")
	# One more of each is taken alone.
	FIELDS._cache["3"] = table(3); FIELDS._order.append("3")
	KEPT._look_in = 0
	check(not KEPT._add_opened(), "a template just read waits")
	KEPT._look_in = 0
	check(KEPT._add_opened() and KEPT._stack.size() == 1 and is_same(KEPT._stack[0], FIELDS._cache["3"]), "only the new template")
	KEPT._stack.clear()
	# The index is dropped and read again.
	DEFINITIONS._metadata = {}
	KEPT._look_in = 0
	KEPT._add_opened()
	DEFINITIONS._metadata = table(3)
	KEPT._look_in = 0
	check(KEPT._add_opened() and is_same(KEPT._stack[0], DEFINITIONS._metadata), "a new index is taken")
	world.free()
	KEPT.reset()
	manifests._shared = kept[0]; DEFINITIONS._metadata = kept[1]
	FIELDS._cache = kept[2]; FIELDS._order = kept[3]

## The guardian and symbol files come with the game, the dungeon table with the
## original pack: shared and as read they are the same.
func original_tables() -> bool:
	KEPT.reset()
	var world: World = World.new()
	world.growth = Growth.new()
	world.growth.guardian_source = GUARDIANS.new()
	world.growth.source523 = SYMBOLS.new()
	# Twice: a first start builds the table, every later one reads its bake,
	# where each key of each row is a text of its own.
	for turn: int in 2:
		world.source_dungeons = DUNGEONS.new()
		world.source_dungeons.load_configured()
	var originals: bool = not (world.source_dungeons._data as Dictionary).is_empty()
	check(originals == PRESENCE.definitions(), "the dungeon table is there with the pack")
	var growth: Growth = world.growth
	var rows: Array = [growth.guardian_source.data, growth.guardian_source._selected_rows, growth.guardian_source.nodes, growth.source523.data]
	var before: Array = rows.map(func(part: Variant) -> PackedByteArray: return var_to_bytes(part))
	var node: Dictionary = growth.guardian_source.nodes.values()[0]
	var dungeon: PackedByteArray = var_to_bytes(world.source_dungeons._data)
	var floor_row: Variant = world.source_dungeons._tower_by_id.values()[0] if originals else null
	var memory: int = OS.get_static_memory_usage()
	KEPT.share_now(world, "source_dungeons/_data", false)
	var saved: int = memory - OS.get_static_memory_usage()
	check(var_to_bytes(world.source_dungeons._data) == dungeon, "the dungeon table is the same")
	if originals:
		check(saved > 15000000, "its key names alone are %d KB" % (saved / 1024))
		check(is_same(world.source_dungeons._data.tower[0], floor_row) or world.source_dungeons._data.tower.any(func(row: Dictionary) -> bool: return is_same(row, floor_row)), "its index holds the same rows")
	memory = OS.get_static_memory_usage()
	finish(world)
	saved = memory - OS.get_static_memory_usage()
	check(rows.map(func(part: Variant) -> PackedByteArray: return var_to_bytes(part)) == before, "the guardian and symbol tables are the same")
	check(is_same(growth.guardian_source.nodes.values()[0], node) and growth.guardian_source.data.guardians[0].nodes.any(func(row: Dictionary) -> bool: return growth.guardian_source.nodes.values().any(func(known: Dictionary) -> bool: return is_same(row, known))), "the guardian nodes are still the rows of their table")
	check(saved > 1000000, "equal rows are one: %d KB" % (saved / 1024))
	# Reading a reward puts the original row in its place: the same answers.
	var fresh: RefCounted = GUARDIANS.new()
	for id: String in fresh.nodes:
		for level: int in range(0, 4):
			if fresh.rewards(id, level) != growth.guardian_source.rewards(id, level) or fresh.effects(id, level) != growth.guardian_source.effects(id, level) or fresh.ignore_effects(id, level) != growth.guardian_source.ignore_effects(id, level) or fresh.upgrade(id, level) != growth.guardian_source.upgrade(id, level):
				check(false, "guardian node %s level %d" % [id, level])
	check(rows.map(func(part: Variant) -> PackedByteArray: return var_to_bytes(part)) == before, "and reading them changes nothing")
	world.source_dungeons = null
	world.free()
	KEPT.reset()
	return originals
