extends SceneTree
## A lucky bag that names a test card gives another item with the same card
## instead. The lowest such item could be one the game removed ("(이벤트)"
## label or a deletion date), and a box never gives a removed item, so the
## whole box stayed closed: 희귀 마법인형 카드 상자 (혼돈의 개미굴 monsters) and
## 약탈한 상자 (해적섬 monsters) said "사용할 수 없는 물품입니다." every time.
## Actual Main with the original pack, through the bag's own input path.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const BOXES := [259513, 162513]
const DRAKE_TEST_CARD := 978
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BOX_SUBSTITUTE_RETIRED_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world.level = 85
			pack_ran = true
			substitutes()
			for id: int in BOXES:
				supply(id)
				await open(id)
		world.queue_free()
		for i: int in 4: await process_frame
	print("BOX_SUBSTITUTE_RETIRED_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "boxes with a removed substitute on actual Main")))
	quit(0 if failures.is_empty() else 1)

## No test card is replaced by a removed item, and the replacement still is
## the same card.
func substitutes() -> void:
	PROJECTION._substitute_for({"ID":0})
	var wrong: Array = []
	var live: int = 0
	var cards: int = 0
	for key: String in PROJECTION._substitutes:
		if not key.begins_with("BuffCardID:"): continue
		for id: int in PROJECTION._substitutes[key].test:
			var chosen: Dictionary = PROJECTION._substitute_for({"ID":id})
			if chosen.has("card_id"):
				cards += 1
				if chosen.by != key and not PROJECTION._substitutes[chosen.by].test.has(id): wrong.append(id)
			elif chosen.has("item_class_id"):
				live += 1
				if RETIRED.item(chosen.item_class_id) or not PROJECTION._substitutes[chosen.by].items.has(int(chosen.item_class_id)): wrong.append(id)
	evidence["test_cards"] = {"item":live, "card":cards}
	check(live > 0 and cards > 0 and wrong.is_empty(), "test cards never become a removed item: " + str(wrong.slice(0, 20)))
	var drake: Dictionary = PROJECTION._substitute_for({"ID":DRAKE_TEST_CARD})
	evidence["drake"] = drake
	check(str(drake.get("by", "")).begins_with("BuffCardID:"), "the drake card stays the drake card: " + str(drake))

## Monsters of the original drop table still give the box.
func supply(id: int) -> void:
	var npcs: Dictionary = {}
	for row: Dictionary in SOURCE.rows_matching("NpcItemDropView", "ItemClassID", {id:true}): npcs[int(row.NpcClassID)] = true
	var dropping: Array = npcs.keys().filter(func(npc: int) -> bool: return DROPS.drop_item_ids(npc).has(id))
	evidence["npcs_%d" % id] = [npcs.size(), dropping.size()]
	check(not dropping.is_empty() and not RETIRED.item(id), "monsters drop box #%d" % id)

func held(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return str(world.item_instances[uid].name) + "@@@" + uid
	return ""

func open(id: int) -> void:
	var before_cards: String = var_to_str(world.card_draw_fusion.owned) + var_to_str(world.card_draw_fusion.counts if "counts" in world.card_draw_fusion else {})
	if not check(INV.commit(world, [{"item_class_id":id, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "box #%d granted" % id): return
	var name: String = held(id).get_slice("@@@", 0)
	var bag: Dictionary = world.inventory.duplicate()
	world.item_use_cooldowns = {}
	world.hud.message_label.text = ""
	await world._activate_inventory_input(held(id))
	for i: int in 4: await process_frame
	var said: String = world.hud.message_label.text
	var gained: Array = world.inventory.keys().filter(func(key: String) -> bool: return key != name and int(world.inventory[key]) > int(bag.get(key, 0)))
	var card_changed: bool = before_cards != var_to_str(world.card_draw_fusion.owned) + var_to_str(world.card_draw_fusion.counts if "counts" in world.card_draw_fusion else {})
	evidence["open_%d" % id] = {"said":said, "gained":gained, "card":card_changed}
	check(int(world.inventory.get(name, 0)) == 1 and (not gained.is_empty() or card_changed), "box #%d opens once and gives a reward: %s" % [id, said])
