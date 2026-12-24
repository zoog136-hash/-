extends SceneTree
## Growth rules of the original 523 tables on actual Main:
## - 엘릭서 4151: ConstantData 651 MaxElixirCount (35 a character), 282
##   MaxStatValue (stat 50, plus the 성장의 심장 extension) and 52661
##   LimitElixirStatCount (20 a stat); an older save keeps its count.
## - a level-up gives Experience.StatBonus of the reached level, on every
##   road (hunting, recovery, monster book and event rewards).
## - the extension of the elixir limit to 45: every step of ElixirExtendCost
##   and ElixirStatExtend through extend_elixir_limit and the original button.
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
		await extension()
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
	# A stat reset clears the per-stat counts in its own save; the total stays.
	var part: Dictionary = service.export_state()
	service.clear_elixir_stats(part)
	check(STACK.sealed_save(world, {"consumable_state":part}) == OK, "a save with cleared per-stat counts")
	world._load_game(true)
	check(service.elixir_stats_used.is_empty() and service.elixirs_used == 34 and service.elixir_refusal("DEX").is_empty(), "after it DEX takes elixirs again, the total stays 34")
	check(eat("WIS") and service.elixirs_used == total and world.wis_stat == 17, "the 35th elixir, on another stat")
	refused("WIS", "엘릭서를 더 이상 사용할 수 없습니다 · 최대 35개", "the 36th elixir")
	# A count above the limit is not cut; it only refuses the next use.
	load_older({"elixirs_used":40, "half_elixirs_used":30, "permanent_damage_bonuses":{"melee_damage":30, "ranged_damage":0, "magic_damage":0}})
	check(service.elixirs_used == 40 and world.dex_stat == 36 and world.con_stat == 51, "a saved count of 40 stays 40")
	refused("WIS", "엘릭서를 더 이상 사용할 수 없습니다", "over the limit: no further elixir")
	check(service.half_elixirs_used == 10 and service.permanent_damage_bonus("melee_damage") == 10, "the retired half elixir and damage counters keep their own limit of 10")
	check(world._save_game(true) == OK and int(JSON.parse_string(FileAccess.get_file_as_string(world.save_path())).consumable_state.elixirs_used) == 40, "and is saved as 40")
	evidence["elixirs"] = {"total":total, "stat":top, "per_stat":each}

func reject_save(_path: String, _candidate: Dictionary) -> Error: return ERR_CANT_CREATE

## The next roll of world.rng is below (or not below) `chance`.
func aim(chance: int, win: bool) -> void:
	for candidate: int in 10000:
		world.rng.seed = candidate
		var state: int = world.rng.state
		var won: bool = world.rng.randi_range(0, 999999) < chance
		world.rng.state = state
		if won == win: return
	check(false, "a seed for the roll")

func bag_of(name: String) -> int: return int(world.inventory.get(name, 0))

func extension() -> void:
	var steps: Array[Dictionary] = SOURCE.rows("ElixirExtendCost")
	steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.BeforeExtendPoint) < int(b.BeforeExtendPoint))
	check(steps.size() == 10 and SOURCE.rows("ElixirStatExtend").size() == 80, "10 steps and 80 stat rows")
	var raises: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ElixirStatExtend"): raises[[int(row.ElixirExtendPoint), int(row.StatID)]] = int(row.StatMaxPoint)
	const PURE: int = 4141
	var unit: Array = SOURCE.rows("CurrencyUnitClass").filter(func(row: Dictionary) -> bool: return int(row.CurrencyID) == 1804)
	check(unit.size() == 1 and int(unit[0].ClassID) == PURE, "currency 1804 is 퓨어 엘릭서")
	var pure: String = str(world.source_item_record(PURE).name)
	world.bonus_stat_cap_extension = 0
	load_older({"elixirs_used":34})
	check(service.elixir_extension == 0 and service.elixir_limit() == 35 and service.stat_cap("STR") == 50, "a save without the field starts at 35 and stat 50")
	check(not service.export_state().has("elixir_extension"), "and is written without the field")
	world.gold = 100000000
	var before: int = world.gold
	check(not service.extend_elixir_limit(0).ok and world.gold == before and str(world.hud.message_label.text).contains("엘릭서 35개 복용 이후부터"), "refused below 35 used elixirs")
	service.elixirs_used = 35
	world.gold = 1999999
	check(not service.extend_elixir_limit(0).ok and world.gold == 1999999 and str(world.hud.message_label.text).contains("재화가 부족합니다"), "refused without the adena")
	world.gold = 100000000
	check(not service.extend_elixir_limit(1).ok and world.gold == 100000000, "a confirmation of another step pays nothing")
	# Units with a receipt and 11 that an older save counts by name only.
	world.inventory.erase(pure)
	var staged: Dictionary = INV.stage(world, [{"item_class_id":PURE, "amount":120, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "120 퓨어 엘릭서"): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world.inventory[pure] = bag_of(pure) + 11
	check(world._save_game(true) == OK, "saved before the steps")
	var paid: Array = []
	for row: Dictionary in steps:
		var step: int = int(row.BeforeExtendPoint)
		var adena: bool = int(row.CurrencyID) == 1
		var cost: int = int(row.Cost)
		var chance: int = int(row.Probability)
		check(chance == 150000 and int(row.AfterExtendPoint) == step + 1, "step %d: 15%%, +1" % step)
		# A refused save changes neither the cost, the step nor the file.
		var disk: String = FileAccess.get_sha256(world.save_path())
		var held_before: Array = [world.gold, bag_of(pure), service.elixir_extension]
		if step in [0, 3]:
			aim(chance, true)
			var roll: int = world.rng.state
			world.equipment_collections.test_save_writer = reject_save
			check(not service.extend_elixir_limit(step).ok and [world.gold, bag_of(pure), service.elixir_extension] == held_before and FileAccess.get_sha256(world.save_path()) == disk and world.rng.state == roll, "step %d: a refused save changes nothing" % step)
			world.equipment_collections.test_save_writer = Callable()
			STACK._refused_until_ms = 0
			world.patch523_owner_state_problem = ""
			# A failure costs the step's price and gives nothing.
			aim(chance, false)
			var lost: Dictionary = service.extend_elixir_limit(step)
			check(lost.get("ok", false) and not lost.won and service.elixir_extension == step and world.gold == held_before[0] - (cost if adena else 0) and bag_of(pure) == held_before[1] - (0 if adena else cost), "step %d: a failure spends the cost only; %s" % [step, lost])
			held_before = [world.gold, bag_of(pure), service.elixir_extension]
		if not adena and bag_of(pure) < cost:
			check(not service.extend_elixir_limit(step).ok and bag_of(pure) == held_before[1], "step %d: refused with %d of %d" % [step, bag_of(pure), cost])
			staged = INV.stage(world, [{"item_class_id":PURE, "amount":cost, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
			world.inventory = staged.overrides.inventory
			world.item_instances = staged.overrides.item_instances
			held_before[1] = bag_of(pure)
		aim(chance, true)
		var result: Dictionary = service.extend_elixir_limit(step)
		check(result.get("ok", false) and result.won and service.elixir_extension == step + 1 and service.elixir_limit() == 36 + step, "step %d succeeds: limit %d; %s" % [step, service.elixir_limit(), result])
		check(world.gold == held_before[0] - (cost if adena else 0) and bag_of(pure) == held_before[1] - (0 if adena else cost), "step %d costs %d of %s" % [step, cost, row.CurrencyID])
		paid.append([row.CurrencyID, cost])
		var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		check(int(state.consumable_state.elixir_extension) == step + 1 and int(state.gold) == world.gold and int(state.inventory.get(pure, 0)) == bag_of(pure), "step %d: cost and result are in one save" % step)
		var caps: Array = []
		for pair: Array in [["STR", 1], ["INT", 2], ["WIS", 3], ["DEX", 4], ["CON", 5], ["CHA", 6]]:
			if service.stat_cap(pair[0]) != 50 + raises[[step + 1, pair[1]]]: caps.append(pair[0])
		check(caps.is_empty(), "step %d: stat maximum %d; wrong %s" % [step + 1, service.stat_cap("STR"), caps])
	evidence["extension"] = {"paid":paid, "limit":service.elixir_limit(), "stat":service.stat_cap("STR")}
	check(service.elixir_limit() == 45 and service.stat_cap("STR") == 53, "after ten steps 45 elixirs and stat 53")
	before = world.gold
	check(not service.extend_elixir_limit(10).ok and world.gold == before and str(world.hud.message_label.text).contains("확장 완료"), "no eleventh step")
	world._load_game(true)
	check(not world.source_save_blocked and service.elixir_extension == 10 and service.elixir_limit() == 45 and bag_of(pure) >= 0, "the extension survives a reload")
	# The raised maximum holds for elixirs and for stat points.
	service.elixirs_used = 44
	service.elixir_stats_used = {}
	world.str_stat = 52
	world.level = 70
	check(eat("STR") and world.str_stat == 53 and service.elixirs_used == 45, "the 45th elixir raises STR to 53")
	refused("WIS", "최대 45개", "the 46th elixir")
	service.elixirs_used = 44
	refused("STR", "적용 가능한 스탯을 초과하였습니다", "no elixir over stat 53")
	world.dex_stat = 52
	world.stat_points = 2
	for i: int in 2: world._on_stat_increase_requested("DEX")
	check(world.dex_stat == 53 and world.stat_points == 1, "stat points stop at 53 too")
	hearts()
	quest_units(pure)
	await extension_window()

## 성장의 심장 146412 names the maximum with the extension included.
func hearts() -> void:
	const HEART: int = 146412
	var name: String = str(world.source_item_record(HEART).name)
	var staged: Dictionary = INV.stage(world, [{"item_class_id":HEART, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "one 성장의 심장"): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world.level = 90
	world.bonus_stat_cap_extension = 0
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") != name: continue
		var result: Dictionary = STACK.use_bonus_stat_cap(world, uid, STACK.proof(world, uid))
		check(result.get("ok", false) and service.stat_cap("STR") == 54 and str(result.message).contains("최대 54"), "성장의 심장 after ten extensions: %s" % [result])
		break
	world.bonus_stat_cap_extension = 0

## 퓨어 엘릭서 that a quest gave carry another receipt; they pay as well.
func quest_units(pure: String) -> void:
	var quests: Variant = world.quest_service
	world.level = 90
	world.quest_auto.refresh_context(world)
	var given: String = ""
	for id: int in [71794, 71804, 71814, 71824, 71844, 60391, 60401]:
		var key_name: String = "m523:quest:%d" % id
		var quest: Dictionary = quests.index.get(key_name, {})
		if quest.is_empty(): continue
		for step: int in 200:
			var gate: String = str(quests.source.gate(quest, world.quest_auto.context, quests.claimed, int(Time.get_unix_time_from_system())))
			var found: RegExMatch = RegEx.create_from_string("선행 퀘스트 (\\d+) 필요").search(gate)
			if found == null: break
			quests.claimed["m523:quest:" + found.get_string(1)] = true
		if world.quest_auto.complete(world, [key_name] as Array[String]):
			given = key_name
			break
	if not check(not given.is_empty(), "a quest gives 퓨어 엘릭서: %s" % [world.quest_auto.failures]): return
	var owned: Dictionary = service.ELIXIR_EXTENSION.held(world, 4141)
	var kinds: Array = owned.stacks.map(func(stack: Dictionary) -> String: return stack.owned.ownership_kind)
	evidence["quest_units"] = {"quest":given, "total":owned.total, "kinds":kinds, "plain":owned.plain}
	if not check(owned.total >= 10 and not kinds.is_empty(), "they count: %s" % [evidence.quest_units]): return
	service.elixir_extension = 3
	service.elixirs_used = 35
	aim(150000, true)
	var result: Dictionary = service.extend_elixir_limit(3)
	check(result.get("ok", false) and service.elixir_extension == 4 and service.ELIXIR_EXTENSION.held(world, 4141).total == owned.total - 10, "they pay step 3: %s" % [result])
	world._load_game(true)
	check(not world.source_save_blocked and service.elixir_extension == 4 and service.ELIXIR_EXTENSION.held(world, 4141).total == owned.total - 10, "and the save opens with the rest")

## The original 확장 button of the 엘릭서 window's 스탯 page.
func extension_window() -> void:
	# The HUD binds the original UI in a deferred call.
	for i: int in 30:
		if is_instance_valid(world.hud.original_main_ui_controller): break
		await process_frame
	if not is_instance_valid(world.hud.original_main_ui_controller): world.hud._bind_selected_original_main_ui()
	var controller: Variant = world.hud.original_main_ui_controller
	if not check(is_instance_valid(controller), "the original UI is bound: %s" % [world.hud.original_main_ui_bind_problem]): return
	service.elixir_extension = 0
	service.elixirs_used = 35
	world.gold = 5000000
	world.hud.open_stat_distribution()
	for i: int in 5: await process_frame
	if not check(controller.feature_window_is_open("stat_points"), "the original stat page opens"): return
	var window: RefCounted = controller.feature_window("stat_points")
	check(find_source(8340) != null and find_source(9324) != null and find_source(8392) == null, "확장 is shown, 확장 완료 is not")
	check(find_source(12780) != null and find_source(10876) != null and find_source(11752) == null, "엘릭서 count and the empty 확장 횟수 are shown")
	# While an elixir is being placed, a stat at its own limits has no room.
	world.str_stat = 30
	world.int_stat = 30
	service.elixirs_used = 34
	service.elixir_stats_used = {"STR":20}
	window._elixir = {"uid":"", "receipt":{}, "remaining":1}
	var room: Dictionary = window._values().cap
	window._elixir = {}
	service.elixirs_used = 35
	check([room.STR, room.INT, window._values().cap.STR] == [30, 50, 50], "20 elixirs on STR leave no room for another: %s" % room)
	aim(150000, true)
	var asked: Dictionary = window._extend()
	var box: Control = world.hud.get_node("Root").get_node_or_null("TwilightConfirmation")
	if check(asked.ok and str(asked.quoted).contains("성공 확률:15%") and str(asked.quoted).contains("200만") and box != null and world.gold == 5000000, "it asks first: %s" % [asked]):
		for i: int in box._pages.size(): box._accept()
		for i: int in 5: await process_frame
		check(service.elixir_extension == 1 and world.gold == 3000000, "confirming pays 2,000,000 and extends")
		check(find_source(11752) != null and find_source(10876) == null, "확장 횟수 1 / 10 is shown")
	service.elixir_extension = 10
	window._stage()
	for i: int in 3: await process_frame
	check(find_source(8392) != null and find_source(9324) == null, "확장 완료 after the last step")
	window.close()

func find_source(offset: int, node: Node = root) -> Node:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if int(meta.get("node_offset", -1)) == offset and str(meta.get("scene", "")).ends_with("Group_Stat.csb") and node is CanvasItem and node.is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_source(offset, child)
		if found != null: return found
	return null
