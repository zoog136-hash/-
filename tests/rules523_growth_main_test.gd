extends SceneTree
## Growth rules of the original 523 tables on actual Main:
## - 엘릭서 4151: ConstantData 651 MaxElixirCount (35 a character), 282
##   MaxStatValue (stat 50, plus the 성장의 심장 extension) and 52661
##   LimitElixirStatCount (20 a stat); an older save keeps its count.
## - a level-up gives Experience.StatBonus of the reached level, on every
##   road (hunting, recovery, monster book and event rewards).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const ELIXIR: int = 4151
var world: Node
var service: Node
var key: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_GROWTH_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "RULES523_GROWTH_RESULT", "elixir limits and stat points on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.save_timer = -100000
	if check(QA.enter_game(world), "actual Main and character entry"):
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		world.background_transactions_enabled = false
		service = world.consumable_service
		stat_points()
		elixirs()
	print("RULES523_GROWTH_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	world.queue_free()
	for i: int in 4: await process_frame
	quit(0 if failures.is_empty() else 1)

func constant(id: int, name: String) -> int:
	var row: Dictionary = SOURCE.row("ConstantData", id)
	check(row.get("Name") == name, "ConstantData %d is %s" % [id, name])
	return int(row.get("Value", -1))

## Experience.StatBonus summed over the levels in (from, to].
func bonus(from: int, to: int) -> int:
	var total: int = 0
	for row: Dictionary in SOURCE.rows("Experience"):
		if int(row.Level) > from and int(row.Level) <= to: total += int(row.StatBonus)
	return total

func stat_points() -> void:
	var wrong: Array = []
	var rows: Array = SOURCE.rows("Experience")
	for row: Dictionary in rows:
		if world._stat_points_for_level_up(int(row.Level)) != int(row.StatBonus): wrong.append(int(row.Level))
	check(rows.size() == 160 and wrong.is_empty(), "every level gives its Experience.StatBonus; wrong: %s" % [wrong])
	check(world._stat_points_for_level_up(161) == 0, "no row, no point")
	world.level = 35
	world.stat_points = 5
	var given: Dictionary = {}
	for target: int in range(36, 93):
		world.exp_need = 100
		world.experience = 100
		world._check_level_up()
		if target in [36, 50, 70, 80, 92]:
			given[target] = world.stat_points - 5
			check(world.level == target and world.stat_points == 5 + bonus(35, target), "Lv.35 -> %d: +%d of %d" % [target, world.stat_points - 5, bonus(35, target)])
			check(int(world.hud.character_state.get("level", 0)) == target, "the HUD shows Lv.%d, points or not" % target)
	check([given[36], given[50], given[92]] == [0, 2, 44], "36: 0, 36-50: 2, 36-92: 44; %s" % [given])
	evidence["points_from_35"] = given
	# The other roads that project a level-up.
	for road: Array in [[35, 0], [39, 1], [50, 1]]:
		world.level = int(road[0])
		world.stat_points = 5
		world.exp_need = 1000
		world.experience = 0
		var book: Dictionary = world.monsterbook523_runtime.economy.experience_state(1000)
		check(int(book.level) == int(road[0]) + 1 and int(book.stat_points) == 5 + int(road[1]), "monster book reward from Lv.%d: +%d" % road)
		var recovered: Dictionary = world.death_recovery._exp_gain(1000)
		check(int(recovered.level) == int(road[0]) + 1 and int(recovered.get("stat_points", 5)) == 5 + int(road[1]), "EXP recovery from Lv.%d: +%d" % road)
		var staged: Dictionary = {"experience":0, "exp_need":1000, "level":int(road[0]), "stat_points":5}
		check(world.unconfirmed523._reward({"kind":"experience", "amount":1000}, staged, {}, {}).is_empty() and int(staged.level) == int(road[0]) + 1 and int(staged.stat_points) == 5 + int(road[1]), "event reward from Lv.%d: +%d" % road)

func held() -> int: return int(world.inventory.get(key, 0))

func eat(stat: String) -> bool:
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") != key: continue
		var owned: Dictionary = STACK.proof(world, uid)
		return service.apply_owned_elixir(stat, uid, owned.receipt, int(owned.remaining))
	return false

## The next use is refused with `text` and keeps the item, stat and count.
func refused(stat: String, text: String, label: String) -> void:
	var before: Array = [held(), service._stat_value(stat), service.elixirs_used]
	check(not eat(stat) and [held(), service._stat_value(stat), service.elixirs_used] == before and str(world.hud.message_label.text).contains(text), "%s; message: %s" % [label, world.hud.message_label.text])

## Saves, gives the file this older consumable_state part, and loads it.
func load_older(changes: Dictionary) -> void:
	check(world._save_game(true) == OK, "saved")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	data.consumable_state.erase("elixir_stats_used")
	data.consumable_state.merge(changes, true)
	var file := FileAccess.open(world.save_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	world._load_game(true)
	check(not world.source_save_blocked, "the older save opens")

func elixirs() -> void:
	var total: int = constant(651, "MaxElixirCount")
	var top: int = constant(282, "MaxStatValue")
	var each: int = constant(52661, "LimitElixirStatCount")
	check([total, top, each] == [35, 50, 20], "original limits %s" % [[total, top, each]])
	world.level = 70
	world.experience = 0
	world.exp_need = 1 << 40
	world.stat_points = 5
	for stat: String in ["str", "dex", "con", "int", "wis", "cha"]: world.set(stat + "_stat", 16)
	world.con_stat = 47
	key = str(world.source_item_record(ELIXIR).name)
	var staged: Dictionary = INV.stage(world, [{"item_class_id":ELIXIR, "amount":60, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "60 original elixirs as a stack"): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	# An old save at the former limit goes on from there.
	load_older({"elixirs_used":10})
	check(service.elixirs_used == 10 and world.con_stat == 47 and world.stat_points == 5 and held() == 60, "an older save keeps count, stats and points")
	for i: int in 3: check(eat("CON"), "elixir on CON %d" % (47 + i))
	check(world.con_stat == top and service.elixirs_used == 13 and held() == 57, "the 11th to 13th elixirs work and CON passes 45 to 50")
	refused("CON", "적용 가능한 스탯을 초과하였습니다", "no elixir over stat 50")
	world.bonus_stat_cap_extension = 1
	check(eat("CON") and world.con_stat == top + 1, "성장의 심장 raises the elixir's stat maximum too")
	refused("CON", "적용 가능한 스탯을 초과하였습니다", "no elixir over the raised maximum")
	for i: int in each: check(eat("DEX"), "DEX elixir %d" % (i + 1))
	check(world.dex_stat == 36 and service.elixirs_used == 34, "20 elixirs on DEX, 34 in all")
	refused("DEX", "적용 가능한 스탯을 초과하였습니다", "the 21st elixir on one stat")
	check(world._save_game(true) == OK, "saved with per-stat counts")
	world._load_game(true)
	check(service.elixir_stats_used == {"CON":4, "DEX":20} and service.elixirs_used == 34 and world.dex_stat == 36, "counts after a reload: %s" % service.elixir_stats_used)
	refused("DEX", "적용 가능한 스탯을 초과하였습니다", "still refused after a reload")
	check(eat("WIS") and service.elixirs_used == total and world.wis_stat == 17, "the 35th elixir, on another stat")
	refused("WIS", "엘릭서를 더 이상 사용할 수 없습니다 · 최대 35개", "the 36th elixir")
	# A count above the limit is not cut; it only refuses the next use.
	load_older({"elixirs_used":40, "half_elixirs_used":30, "permanent_damage_bonuses":{"melee_damage":30, "ranged_damage":0, "magic_damage":0}})
	check(service.elixirs_used == 40 and world.dex_stat == 36 and world.con_stat == 51, "a saved count of 40 stays 40")
	refused("WIS", "엘릭서를 더 이상 사용할 수 없습니다", "over the limit: no further elixir")
	check(service.half_elixirs_used == 10 and service.permanent_damage_bonus("melee_damage") == 10, "the retired half elixir and damage counters keep their own limit of 10")
	check(world._save_game(true) == OK and int(JSON.parse_string(FileAccess.get_file_as_string(world.save_path())).consumable_state.elixirs_used) == 40, "and is saved as 40")
	evidence["elixirs"] = {"total":total, "stat":top, "per_stat":each}
