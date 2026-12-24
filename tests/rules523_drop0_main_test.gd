extends SceneTree
## 축복 0단계 드롭 on actual Main with the original pack. A rolled item drops at
## benefit stage 0 only when its ItemClass.EinasadLevel is 0; the items the
## quests need are the one exception (zero_blessing_drop523.gd QUEST_ITEMS).
##  1. every original drop item (NpcItemDropView) against its own column, with
##     the count under the rule before 2026-12-24 in the evidence;
##  2. the exceptions, derived again from QuestGoal/Goal, the game's own recipes
##     and boxes, and no quest item that dropped at stage 0 before stops now;
##  3. real deaths of an original boss at 0, at 1 and at 0 with 드래곤의 보호.
##   godot --headless --path . --script res://tests/rules523_drop0_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const AIN = preload("res://scripts/ainhasad_service.gd")
## Goal types whose GoalClassID is an ItemClass ID (MiniGameTreasureAcquire and
## TryItemCraftTarget name a treasure and an ItemCraft instead).
const ITEM_GOALS: Array[String] = ["ItemPay","ItemProduce","ItemCollect","ItemGet","ItemUse","ItemBuy","EquipItem","MerchantSellItem"]
## Goals whose item can also be made: its recipe materials count as needed.
const MADE_GOALS: Array[String] = ["ItemPay","ItemProduce","ItemCollect","ItemGet"]
## [공허의 사원][보스] 공허의 기르타스: its rows hold level 0 items, level 1 items
## and quest items.
const BOSS := 89102
const KILLS := 60
var world: Node
var table: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var level: Dictionary = {}
## {ItemClass ID: true} of the drop items some monster this game places drops; the
## [이벤트] monsters are not placed (current523_source_spawns PLACED_ELSEWHERE).
var placed: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_DROP0_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var ran: bool = PRESENCE.definitions()
	if ran:
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world), "actual Main entry"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			var rule: Variant = (world.get_script() as Script).get_script_constant_map().get("ZERO_BLESSING_DROP")
			if check(rule is Script, "the stage-0 drop rule has its owner"): table = rule.QUEST_ITEMS
			var event: Dictionary = {}
			for row: Dictionary in SOURCE.rows("NpcItemDropView"):
				var npc: int = int(row.NpcClassID)
				if not event.has(npc): event[npc] = str(SOURCE.row("NpcClass", npc).get("Name", "")).contains("[이벤트]")
				level[int(row.ItemClassID)] = -1
				if not event[npc]: placed[int(row.ItemClassID)] = true
			for id: int in level: level[id] = int(SOURCE.row("ItemClass", id).get("EinasadLevel", -1))
			var before: Dictionary = old_rule()
			every_drop_item(before)
			quest_items(before)
			deaths()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_DROP0_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original drops at 0 blessing on actual Main")))
	quit(0 if failures.is_empty() else 1)

func drops_now(id: int) -> bool:
	return world._drops_without_blessing({"item_name":"", "source_m_drop_proof":{"source_item_class_id":id}})

func item_name(id: int) -> String:
	return str(SOURCE.row("DescData_Korean", int(SOURCE.row("ItemClass", id).get("DescID", 0))).get("Description", ""))

## The rule before 2026-12-24: only tradable equipment stopped.
func old_rule() -> Dictionary:
	var equipment: Dictionary = {}
	for item: Variant in (world.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if item is Dictionary and level.has(int(item.get("source_item_class_id", -1))) and world._equipment_slot_base(item) != "": equipment[int(item.source_item_class_id)] = true
	var before: Dictionary = {}
	for id: int in level: before[id] = not equipment.has(id) or AIN.untradable_equipment_id(id)
	return before

func every_drop_item(before: Dictionary) -> void:
	var count: Dictionary = {"drop_items":level.size(), "before":0, "original":0, "now":0, "stops":0, "starts":0}
	var stops: Array = []
	var starts: Array = []
	var wrong: Array = []
	for id: int in level:
		var now: bool = drops_now(id)
		count.before += int(before[id])
		count.original += int(level[id] == 0)
		count.now += int(now)
		if before[id] and not now: stops.append(id)
		if now and not before[id]: starts.append(id)
		if now != (level[id] == 0 or table.has(id)): wrong.append(id)
	count.stops = stops.size()
	count.starts = starts.size()
	evidence["count"] = count
	evidence["stops"] = stops.slice(0, 400).filter(func(id: int) -> bool: return id % 7 == 0).slice(0, 25).map(item_name)
	evidence["starts"] = starts.map(item_name)
	check(level.size() == 2379 and not level.values().has(-1), "2,379 original drop items (%d)" % level.size())
	check(wrong.is_empty(), "every drop item follows its EinasadLevel or the quest table: %s" % str(wrong.slice(0, 20)))
	# An entry without an original ID has no column: equipment stops, the rest
	# drops, as before.
	var gear: String = ""
	for item: Variant in (world.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if item is Dictionary and world._equipment_slot_base(world._find_catalog_item_record(str(item.get("name", "")))) != "":
			gear = str(item.name)
			break
	check(gear != "" and not world._drops_without_blessing({"item_name":gear}) and world._drops_without_blessing({"item_name":""}), "without an original ID equipment stops and the rest drops (%s)" % gear)
	# 오만의 탑 정상 이동 주문서 1, 무기 마법 주문서 0, 고급 가죽 1 and a quest item.
	check(not drops_now(160413) and drops_now(137) and drops_now(3642), "정상 이동 주문서 stops, 무기 마법 주문서 and the quest's 고급 가죽 drop")

## A drop item the column stops, and one that really still drops at stage 0.
func stopped(id: int) -> bool: return level.get(id, 0) == 1
func still_drops(id: int) -> bool: return level.get(id, 1) == 0 and placed.has(id)

func quest_items(before: Dictionary) -> void:
	var types: Dictionary = {}
	for row: Dictionary in SOURCE.rows("GoalType"): types[int(row.ID)] = str(row.Name)
	var linked: Dictionary = {}
	for row: Dictionary in SOURCE.rows("QuestGoal"): linked[int(row.GoalID)] = true
	var goals: Dictionary = {}
	var cards: Dictionary = {}
	var make: Array[int] = []
	for row: Dictionary in SOURCE.rows("Goal"):
		if not linked.has(int(row.ID)): continue
		var type: String = types.get(int(row.GoalTypeID), "")
		var id: int = int(row.GoalClassID)
		if type == "BuffCardGet": cards[id] = true
		if not type in ITEM_GOALS or id <= 0: continue
		goals[id] = true
		if type in MADE_GOALS and not make.has(id): make.append(id)
	var needed: Dictionary = {}
	for id: int in goals:
		if stopped(id): needed[id] = true
	var direct: int = needed.size()
	# Recipes the game offers. A chain ends at a material that still drops from a
	# monster this game places (각성서 조각 is level 0, but only event bosses hold it).
	var recipes: Dictionary = {}
	for recipe: Dictionary in world.patch523_equipment.recipes.values():
		var outputs: Array = recipe.outcomes if recipe.has("outcomes") else [recipe.result]
		for output: Dictionary in outputs:
			if int(output.quantity) > 0: recipes.get_or_add(int(output.source_id), []).append(recipe)
	var parts: Dictionary = {}
	var at: int = 0
	while at < make.size():
		var made: int = make[at]
		at += 1
		if not goals.has(made) and still_drops(made): continue
		for recipe: Dictionary in recipes.get(made, []):
			for slot: Dictionary in recipe.material_slots:
				var ids: Array = slot.candidates.map(func(material: Dictionary) -> int: return int(material.source_id))
				if ids.any(still_drops): continue
				for id: int in ids:
					parts[id] = true
					if stopped(id): needed[id] = true
					if not make.has(id): make.append(id)
	var crafted: int = needed.size() - direct
	# Boxes among the stopped drops that hold a goal item, a goal card or such a
	# material.
	var wanted: Dictionary = goals.merged(parts)
	for id: int in level:
		if not stopped(id) or needed.has(id): continue
		var record: Dictionary = DROPS.definition_id(str(id)).get("native_record", {})
		if record.is_empty(): continue
		var spec: Dictionary = FIELDS.full(record).get("source_use_spec", {})
		for reward: Dictionary in spec.get("rewards", []) + spec.get("fixed_rewards", []):
			var held: int = int(reward.get("item_class_id", 0)) if reward.get("item_class_id") != null else 0
			if held > 0 and (wanted.has(held) or gives_card(held, cards)): needed[id] = true
	evidence["quest"] = {"goal_items":goals.size(), "direct":direct, "craft":crafted, "box":needed.size()-direct-crafted, "table":table.size()}
	check(needed.keys().filter(func(id: int) -> bool: return not table.has(id)).is_empty(), "every needed item is in the table: %s" % str(needed.keys().filter(func(id: int) -> bool: return not table.has(id))))
	check(table.keys().filter(func(id: int) -> bool: return not needed.has(id)).is_empty(), "the table holds only needed items: %s" % str(table.keys().filter(func(id: int) -> bool: return not needed.has(id))))
	for id: int in table:
		check(drops_now(id) and before.get(id, false), "%d %s still drops at stage 0" % [id, item_name(id)])
		check(str(table[id]).begins_with(item_name(id) + " · "), "%d names the original item: %s" % [id, table[id]])
	check(goals.keys().filter(func(id: int) -> bool: return level.has(id) and before[id] and not drops_now(id)).is_empty(), "no quest goal item drops less than before")
	check(parts.keys().filter(func(id: int) -> bool: return level.has(id) and before[id] and not drops_now(id)).is_empty(), "no required quest material drops less than before")

func gives_card(id: int, cards: Dictionary) -> bool:
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if cards.has(int(bonus.get("Value", 0))) and str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) == "BuffCardID": return true
	return false

## The original ItemClass IDs KILLS deaths of BOSS leave on the floor.
func floor_ids(identity: Dictionary, blessing: int, orb: bool) -> Dictionary:
	var seen: Dictionary = {}
	for i: int in KILLS:
		world._clear_drops()
		world.ain_service.blessing = blessing
		world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + 3600 if orb else 0
		var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
		world.monsters_root.add_child(actor)
		actor.setup({"name":"검증 보스", "lv":1, "hp":10, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
		actor.set_process(false)
		actor.set_physics_process(false)
		actor.global_position = world.player.global_position
		actor.is_boss = true
		actor.loot_source_identity = identity.duplicate(true)
		if not actor.died.is_connected(world._on_monster_died): actor.died.connect(world._on_monster_died)
		world.rng.seed = 5230 + i
		actor.take_damage(actor.hp)
		for record: Dictionary in world.ground_loot.records.values():
			var id: int = int(record.get("item_record", {}).get("source_m_drop_proof", {}).get("source_item_class_id", -1))
			if id > 0: seen[id] = true
		actor.free()
	world._clear_drops()
	return seen

func deaths() -> void:
	world._clear_monsters()
	var record: Dictionary = world.BASE508.npc_record(BOSS, {"is_boss":true, "atk":8, "speed":70.0, "drop":[]})
	var projected: Variant = world.patch523_npc_spells.catalog.project_actor_record(record)
	if projected is Dictionary: record = projected
	var identity: Dictionary = DROPS.identity(record, world.patch523_npc_spells.catalog)
	if not check(DROPS.native(identity), "the original boss has its drop identity"): return
	var empty: Dictionary = floor_ids(identity, 0, false)
	var one: Dictionary = floor_ids(identity, 1, false)
	var orb: Dictionary = floor_ids(identity, 0, true)
	var gated := func(id: int) -> bool: return level.get(id, 0) == 1 and not table.has(id)
	evidence["boss"] = {"at_0":empty.keys().map(item_name), "at_1":one.size(), "orb":orb.size(), "stopped_seen_at_1":one.keys().filter(gated).size()}
	check(empty.keys().any(func(id: int) -> bool: return level.get(id, -1) == 0), "at 0 the level 0 items drop")
	check(empty.keys().filter(gated).is_empty(), "at 0 no level 1 item drops: %s" % str(empty.keys().filter(gated).map(item_name)))
	check(empty.keys().any(func(id: int) -> bool: return table.has(id)), "at 0 the boss still drops a quest item")
	check(one.keys().any(gated), "at 1 level 1 items drop")
	check(orb.keys().any(gated), "at 0 with 드래곤의 보호 level 1 items drop")
