extends SceneTree
## The 62 original combinations with the cards and items the game really gives
## (records of ItemClass numbers, "m523:item:<id>", names ending in 원본#<id>),
## on actual Main with the original pack. Before 2026-12-26 only "m508:item:<id>"
## counted, so no combination could be applied, and the 20 with a server set had
## no server to be checked against.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
const WOLF := 64 # 장검 +9, 근거리 명중 +1
const QUEEN := 244 # 이실로테의 보호 +5, 최대 HP +1000
const RINGS := 164 # 심연의 반지 and 멸마의 반지, two slots
const KNIGHT := 314 # server set 772
var world: Node
var runtime: Object
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COMBINATION_OWNED_ITEMS_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "COMBINATION_OWNED_ITEMS_RESULT", "original combinations with owned items on actual Main"): return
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
		world.level = 90
		runtime = world.combinations
		if check(runtime.problem.is_empty() and runtime.rows.size() == 62, "62 combinations: " + runtime.problem):
			every_combination()
			identity()
			worn_and_lost()
			servers()
			await saved()
	world.queue_free()
	for i: int in 4: await process_frame
	print("COMBINATION_OWNED_ITEMS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func empty_bag() -> void:
	world.equipped_items = {}
	world.inventory = {}
	world.item_instances = {}
	world.card_draw_fusion.owned = {"변신":{}, "마법인형":{}, "성물":{}}
	changed()

func changed() -> void:
	runtime.invalidate()
	world._invalidate_equipment_static()

func give(id: int, level: int, bless: int = 1) -> String:
	var known: Array = world.item_instances.keys()
	var staged: Dictionary = ITEMS.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":bless, "enchant":level}], ORIGIN)
	if not check(staged.get("ok", false), "item #%d is given: %s" % [id, staged.get("error", "")]): return ""
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	changed()
	for uid: String in world.item_instances:
		if uid not in known: return uid
	return ""

func cards(combo: Dictionary) -> void:
	for slot: Dictionary in combo.slots:
		for req: Dictionary in slot.candidates:
			if int(req.kind) == 24: continue
			var category: String = "변신" if int(req.kind) == 14 else "마법인형"
			var key: String = "source:m508:%d:%d" % [1 if int(req.kind) == 14 else 2, int(req.class_id)]
			check(world.card_draw_fusion.known_ids[category].has(key), "%s is a card of the game" % key)
			world.card_draw_fusion.owned[category][key] = true
	changed()

func gear(combo: Dictionary) -> Array: return combo.slots.filter(func(slot: Dictionary) -> bool: return int(slot.candidates[0].kind) == 24)

func select(id: int) -> void:
	runtime.progress.selected_id = id
	changed()

func numbers() -> Dictionary:
	var out: Dictionary = {}
	var sheet: Dictionary = world._character_stats_snapshot()
	for key: String in sheet:
		if sheet[key] is int or sheet[key] is float: out[key] = float(sheet[key])
	return out

## Each combination with each of its items; nothing starts by itself; one level
## of enchantment too few is refused; what choosing it changes on the sheet.
func every_combination() -> void:
	var changes: Dictionary = {}
	var items: Dictionary = {}
	for id: int in runtime.rows:
		var combo: Dictionary = runtime.rows[id]
		var slots: Array = gear(combo)
		var most: int = 0
		for slot: Dictionary in slots: most = maxi(most, slot.candidates.size())
		for pick: int in most:
			empty_bag()
			cards(combo)
			check(not runtime.evaluate(id).ok, "%s needs its items" % combo.name)
			for slot: Dictionary in slots:
				var req: Dictionary = slot.candidates[mini(pick, slot.candidates.size() - 1)]
				items[int(req.class_id)] = true
				if int(req.min_enchant) > 0:
					var bag: Array = [world.inventory, world.item_instances]
					give(int(req.class_id), int(req.min_enchant) - 1)
					var low: Dictionary = runtime.evaluate(id)
					check(not low.ok and not low.slots.filter(func(row: Dictionary) -> bool: return row.index == slot.index)[0].ok, "%s: #%d +%d is too low" % [combo.name, req.class_id, int(req.min_enchant) - 1])
					world.inventory = bag[0]
					world.item_instances = bag[1]
				give(int(req.class_id), int(req.min_enchant), 1 + pick % 2)
			var view: Dictionary = runtime.evaluate(id)
			check(view.ok, "%s with items %d: %s" % [combo.name, pick, view.slots.map(func(row: Dictionary) -> bool: return row.ok)])
		check(runtime.stat_record().is_empty(), "%s does not start by itself" % combo.name)
		var before: Dictionary = numbers()
		select(id)
		check(not runtime.stat_record().is_empty() and int(runtime._active.get("id", 0)) == id, "%s runs once chosen" % combo.name)
		var after: Dictionary = numbers()
		var moved: Dictionary = {}
		for key: String in after:
			if not is_equal_approx(after[key], before.get(key, 0.0)): moved[key] = snappedf(after[key] - before.get(key, 0.0), 0.01)
		changes[combo.name] = moved
		select(0)
		check(runtime.stat_record().is_empty(), "%s ends when released" % combo.name)
	check(items.size() == 145, "every one of the 145 original items counted: %d" % items.size())
	evidence["changes"] = changes

## The number decides, never the name; an old record still counts.
func identity() -> void:
	empty_bag()
	cards(runtime.rows[WOLF])
	var uid: String = give(702, 9)
	check(runtime.evaluate(WOLF).ok, "장검 #702 +9")
	var physical: Dictionary = world.item_instances[uid]
	var record: Dictionary = physical.record.duplicate(true)
	for row: Array in [["m508:item:702", 702, true], ["m523:item:702", 929, false], ["m523:item:703", 703, false], ["m523:item:7020", 702, false], ["702", 702, false]]:
		var copy: Dictionary = record.duplicate(true)
		copy["sourceId"] = row[0]
		copy["source_item_class_id"] = row[1]
		world.item_instances[uid] = physical.merged({"record":copy}, true)
		changed()
		check(runtime.evaluate(WOLF).ok == row[2], "%s / %d counts: %s" % row)
	# The name of the row alone is no item of that number.
	var other: Dictionary = record.duplicate(true)
	other["sourceId"] = "m523:item:703"
	other["source_item_class_id"] = 703
	other["name"] = "장검"
	world.item_instances[uid] = physical.merged({"record":other, "name":"장검"}, true)
	world.inventory = {"장검":1}
	changed()
	check(not runtime.evaluate(WOLF).ok, "another item named 장검 does not count")
	# One item fills one slot.
	empty_bag()
	cards(runtime.rows[RINGS])
	give(658, 0)
	give(8751, 0)
	check(not runtime.evaluate(RINGS).ok, "two 심연의 반지 are no 멸마의 반지")
	give(659, 0)
	check(runtime.evaluate(RINGS).ok, "both rings")

## Worn or in the bag alike; losing the item stops the effect, not the choice.
func worn_and_lost() -> void:
	empty_bag()
	cards(runtime.rows[WOLF])
	var sword: String = give(702, 9)
	world._equip_or_acquire_item(world.item_instances[sword].record, false, sword)
	changed()
	check(world._is_instance_equipped(sword) and runtime.evaluate(WOLF).ok, "a worn item counts: %s, %s" % [world._is_instance_equipped(sword), runtime.evaluate(WOLF)])
	empty_bag()
	cards(runtime.rows[QUEEN])
	var uid: String = give(139951, 5)
	select(QUEEN)
	var with_it: int = world._effective_max_hp()
	world.item_instances[uid]["level"] = 4
	changed()
	check(with_it - world._effective_max_hp() == 1000 and runtime.stat_record().is_empty() and int(runtime.progress.selected_id) == QUEEN, "at +4 the 1,000 HP are gone, the choice stays: %d -> %d" % [with_it, world._effective_max_hp()])
	world.item_instances[uid]["level"] = 5
	changed()
	check(world._effective_max_hp() == with_it, "back at +5")
	select(0)

## A server set is checked against the offline KR world 1, or the declared one.
func servers() -> void:
	empty_bag()
	cards(runtime.rows[KNIGHT])
	give(439, 7)
	var kept: Dictionary = world.card_collections.source_server_context()
	check(kept.is_empty() and runtime.evaluate(KNIGHT).ok, "server set 772 holds for the offline world")
	world.card_collections.set_source_server_context({"source_snapshot":"base508", "ServiceRegionCode":"KR", "WorldNo":999999})
	changed()
	check(not runtime.evaluate(KNIGHT).ok, "and not for a declared world outside it")
	world.card_collections.set_source_server_context(kept)
	changed()

## The save holds the choice only, as before.
func saved() -> void:
	empty_bag()
	cards(runtime.rows[QUEEN])
	give(139951, 5)
	var gold: int = world.gold
	var quote: Dictionary = runtime.quote(QUEEN)
	var result: Dictionary = runtime.request_selection(QUEEN, int(quote.revision), "owned-items-test", quote.signature)
	check(result.get("ok", false) and world.gold == gold and world.inventory.size() == 1, "chosen for nothing, the item is kept: %s" % result)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	var entry: Dictionary = data.get("combination523", {})
	var fields: Array = entry.keys()
	fields.sort()
	check(fields == ["last_operation_id", "revision", "selected_id", "version"] and int(entry.selected_id) == QUEEN, "the save has the chosen number: %s" % entry)
	evidence["save_bytes"] = JSON.stringify(entry).length()
	var maximum: int = world._effective_max_hp()
	world._load_game(true)
	world.field_population.set_process(false)
	for i: int in 3: await process_frame
	check(world._effective_max_hp() == maximum and int(runtime._active.get("id", 0)) == QUEEN, "it runs again after loading: %d, %d" % [maximum, world._effective_max_hp()])
