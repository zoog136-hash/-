extends SceneTree
## The big original tables keep one text per key name and one row per equal row
## (kept_table_sharing.gd): same content, order and Dictionaries, less memory,
## a small part each frame.
const KEPT = preload("res://scripts/resources/kept_table_sharing.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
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
	print("KEPT_TABLE_SHARING_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "saved_kb": saved / 1024, "turns": turns}))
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
