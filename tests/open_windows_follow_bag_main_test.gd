extends SceneTree
## Windows left open while the running world changes the bag behind them, and the
## number a normal hit writes in the log (통합 점검 2027-01-01).
## Actual Main with the 523 pack: 제작 and 창고 show the amounts of a pickup, an AUTO
## potion and a reward without moving their lists or building them again, the
## detail of an item closes with its last one, and the log line of a normal hit
## is the number over the monster. Without the pack nothing runs (skipped marker).
const MARK := "OPEN_WINDOWS_FOLLOW_BAG_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const DROP = preload("res://scripts/loot/patch523_monster_drops.gd")
const AMMO = preload("res://scripts/shop/source523_ammo.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
const ORIGIN := {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}
const IRON: int = 379
const POTION: int = 233
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var hud: Node
var ui: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("OPEN_WINDOWS_FOLLOW_BAG_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if PRESENCE.definitions(): await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("hits"), "open windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func title(id: int) -> String: return str(DROP.variant_item(DROP.definition_id(str(id)).get("native_record", {}), 1).get("name", ""))
func held(id: int) -> int: return int(w.inventory.get(title(id), 0))
func give(id: int, amount: int, bless: int = 1) -> bool: return INV.commit(w, [{"item_class_id": id, "amount": amount, "bless_raw": bless, "enchant": 0}], ORIGIN)

func reference(id: int) -> String:
	for uid: String in w.item_instances:
		if w.item_instances[uid].get("name") == title(id): return title(id) + "@@@" + uid
	return ""

## One of `id` is used as AUTO uses it.
func drink() -> bool:
	w.item_use_cooldowns.clear(); w.skill_cooldowns.clear(); w.skill_global_cooldown = 0.0
	w.hp = int(w._effective_max_hp() * 0.6)
	var observed: Dictionary = {}
	w._on_inventory_item_activated_core(reference(POTION), observed)
	return observed.get("used", false)

func pause(seconds: float) -> void: await create_timer(seconds).timeout

## A drop of `id` with the proof of a monster that drops it.
func proven_entry(id: int) -> Dictionary:
	if DEF.not_installed(): return {}
	for row: Dictionary in DEF.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary = DEF.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty(): continue
		DROP._current_source_document({"source_input_identity":DEF.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		for drop: Variant in DROP.data().get("drops",{}).get(str(int(npc.ID)),[]):
			if not drop is Dictionary or int(drop.get("ItemClassID",0)) != id or int(drop.get("Bless",0)) != 1 or int(drop.get("RequiredQuestID",-1)) != 0: continue
			var item: Dictionary = DROP.variant_item(DROP.definition_id(str(id)).get("native_record",{}),1)
			item["source_m_item_id"] = id; item["bless_state"] = "normal"
			var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc.ID),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[drop.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			item["source_m_drop_proof"] = proof
			if ACQUIRE._proof_problem(item,proof,1).is_empty(): return {"item_name":str(item.name),"quantity":1,"item_record":item,"source_m_drop_proof":proof}
	return {}

func pick_up(id: int, amount: int) -> bool:
	var entry: Dictionary = proven_entry(id)
	if not check(not entry.is_empty(), "a monster drops %d" % id): return false
	var drop: Button = w._spawn_ground_drop(str(entry.item_name), w.player.global_position, amount, "follow-%d" % checks, DROP.ground_metadata(entry))
	drop.visible_since -= 100000
	return w._collect_ground_drop(drop)

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w, "요정"), "actual Main"): return
	await QA.wait_for_aden_source(self, w)
	w.set_process(false); w.player.set_physics_process(false); w.field_population.set_process(false)
	w.ai_users.set_enabled(false)
	w._clear_monsters()
	preload("res://tests/weightless_bag.gd").apply(w)
	w.level = 85; w.max_hp = 90000; w.hp = 90000; w.gold = 50000000
	hud = w.hud; ui = hud.original_main_ui_controller
	for i: int in 10: await process_frame
	await craft()
	await warehouse()
	await detail()
	await arrows()
	hits()
	w.queue_free()
	for i: int in 3: await process_frame

func texts(node: Node) -> Array:
	var out: Array = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var at: Node = stack.pop_back()
		if at.is_queued_for_deletion() or at is CanvasItem and not (at as CanvasItem).visible: continue
		stack.append_array(at.get_children())
		if at is Label: out.append(at.text)
		elif at.has_meta("source_text"): out.append(str(at.get_meta("source_text").original_options.text))
		elif at.has_meta("source_bitmap_text"): out.append(str(at.get_meta("source_bitmap_text")._options.text))
	return out

func craft() -> void:
	check(give(IRON, 9), "9 iron")
	w._update_hud("test")
	hud.open_crafting("")
	for i: int in 6: await process_frame
	var x: Object = ui.production_window()
	if not check(x != null and x.is_open(), "제작 opens"): return
	# The player's open brings its lists over the next frames.
	while x.filling(): await process_frame
	x._set_tab("other")
	var recipe: String = ""
	for id: String in x._item_ids:
		var materials: Array = w.crafting.recipes[id].materials
		if materials.size() == 1 and int(materials[0].source_id) == IRON and int(materials[0].quantity) == 10: recipe = id; break
	if not check(not recipe.is_empty(), "a recipe of 10 iron"): return
	x.select_recipe(recipe)
	for i: int in 3: await process_frame
	# The made thing is too heavy for a new character: only the material counts here.
	var short: Callable = func() -> bool: return "재료" in str(x.last_result.quote_reason)
	check(short.call(), "nine are not enough: %s" % x.last_result.quote_reason)
	check(texts(x._scene).has("9/10"), "9/10 is shown: %s" % str(texts(x._scene).filter(func(t: String) -> bool: return "/" in t)))
	# The list is scrolled away from the chosen recipe.
	var far: float = x._scrolls.items.y + 90.0 if x._scrolls.items.y < -90.0 else x._scrolls.items.y - 90.0
	x._scrolls.items.y = far; x._item_content.position.y = far; x._sync_item_rows()
	var scene: Node = x._scene
	var order: Array = x._item_ids.duplicate()
	var asked: int = x.craftable_checks
	var at: int = x._item_ids.find(recipe)
	check(pick_up(IRON, 3) and held(IRON) == 12, "3 iron picked up: %d" % held(IRON))
	await pause(0.8)
	check(texts(x._scene).has("12/10"), "the open 제작 shows the pickup: %s" % str(texts(x._scene).filter(func(t: String) -> bool: return "/" in t)))
	check(x._scene == scene and x._item_ids == order and x._scrolls.items.y == far and x._item_content.position.y == far, "nothing is built again and the list stays")
	check(x.craftable_checks - asked <= x._item_rows.size() + 1, "only the rows in view are asked: %d" % (x.craftable_checks - asked))
	check(not short.call(), "the iron is enough: %s" % x.last_result.quote_reason)
	# A bag that did not change asks nothing; arrows alone neither.
	asked = x.craftable_checks
	w._update_hud("test"); await pause(0.8)
	check(x.craftable_checks == asked, "the same bag is not read again")
	# The material is locked behind the window.
	w._set_item_locked(reference(IRON), true); await pause(0.8)
	check(short.call(), "a locked material is not offered: %s" % x.last_result.quote_reason)
	w._set_item_locked(reference(IRON), false); await pause(0.8)
	check(not short.call(), "and is again: %s" % x.last_result.quote_reason)
	# A run of pickups is shown once.
	asked = x.craftable_checks
	for i: int in 6:
		pick_up(IRON, 1); await process_frame
	await pause(0.8)
	check(texts(x._scene).has("18/10") and x.craftable_checks - asked <= 2 * (x._item_rows.size() + 1), "six pickups are read at most twice: %d" % (x.craftable_checks - asked))
	evidence["craft"] = [recipe, at, x._item_ids.size()]
	await adena(x)
	x._close_requested()
	for i: int in 3: await process_frame

## Kills bring adena and no item: the amount held follows where a recipe shows it.
func adena(x: Object) -> void:
	var paid: String = ""
	var free: String = ""
	for id: String in x._item_ids:
		var recipe: Dictionary = w.crafting.recipes[id]
		if int(recipe.get("adena", 0)) > 1000 and paid.is_empty(): paid = id
		if int(recipe.get("adena", 0)) == 0 and free.is_empty() and not recipe.materials.any(func(row: Dictionary) -> bool: return "아데나" in str(row.get("item", ""))): free = id
	if not check(not paid.is_empty() and not free.is_empty(), "a recipe with a fee and one without"): return
	var fee: int = int(w.crafting.recipes[paid].adena)
	w.gold = fee - 500; w._update_hud("test")
	x.select_recipe(paid)
	await pause(0.8)
	var shown: Callable = func() -> bool: return texts(x._scene).has("%s/%s" % [x._number(w.gold), x._number(fee)])
	check(x.get("shown_gold") != -1 and shown.call(), "the fee is shown: %s" % str(texts(x._scene).filter(func(t: String) -> bool: return "/" in t)))
	var scene: Node = x._scene
	for change: int in [777, -400]:
		w.gold += change
		w._queue_event_ui("", "", true) # As a kill publishes it.
		await pause(0.8)
		check(shown.call() and x._scene == scene, "%+d adena is followed in place: %s" % [change, str(texts(x._scene).filter(func(t: String) -> bool: return "/" in t))])
	var asked: int = x.craftable_checks
	for i: int in 6:
		w.gold += 1; w._queue_event_ui("", "", true); await process_frame
	await pause(0.8)
	check(shown.call() and x.craftable_checks - asked <= 2 * (x._item_rows.size() + 1), "six kills are read at most twice: %d" % (x.craftable_checks - asked))
	w.gold = 50000000; w._update_hud("test")
	x.select_recipe(free)
	await pause(0.8)
	asked = x.craftable_checks
	w.gold += 5; w._queue_event_ui("", "", true)
	await pause(0.8)
	check(x.get("shown_gold") in [null, -1] and x.craftable_checks == asked, "a recipe without a fee reads nothing for adena")
	# The fee is drawn by a tap, then the wallet is again what it was before.
	var back: int = w.gold
	w.gold += 90; w._queue_event_ui("", "", true); await pause(0.8)
	x.select_recipe(paid)
	w.gold = back; w._queue_event_ui("", "", true); await pause(0.8)
	check(shown.call(), "an amount that returns is followed: %s" % str(texts(x._scene).filter(func(t: String) -> bool: return "/" in t)))

func rows_of(s: Object, id: int) -> Array: return s._rows.bag.filter(func(row: Dictionary) -> bool: return row.name == title(id)).map(func(row: Dictionary) -> int: return int(row.count))

func same_rows(s: Object, where: String) -> void:
	var have: Array = [s._rows.bag.duplicate(true), s._whole.bag.duplicate(true), s._count_text("bag")]
	var drawn: Dictionary = {}
	for line: int in s._drawn.bag: drawn[line] = s._drawn.bag[line].key
	s.refresh()
	var again: Dictionary = {}
	for line: int in s._drawn.bag: again[line] = s._drawn.bag[line].key
	check(have == [s._rows.bag, s._whole.bag, s._count_text("bag")] and drawn == again, "%s: the rows are those of a full reading" % where)

func warehouse() -> void:
	var others: int = 0
	for id: int in range(1, 3000):
		if others >= 60: break
		if id in [IRON, POTION] or title(id).is_empty() or w.inventory.has(title(id)): continue
		if give(id, 1): others += 1
	check(give(POTION, 30), "30 potions")
	var potions: int = held(POTION)
	w._update_hud("test")
	hud.open_warehouse()
	for i: int in 6: await process_frame
	var s: Object = ui.storage_window()
	if not check(s != null and s.is_open(), "창고 opens"): return
	var scroller: Object = s._scrollers.bag
	scroller.y = -150.0; scroller.content.position.y = -150.0; scroller.keep(); s._ensure_lines("bag")
	var place: float = scroller.content.position.y
	var scene: Node = s._scene
	var lines: Dictionary = {}
	for line: int in s._drawn.bag: lines[line] = s._drawn.bag[line].scene
	check(drink() and held(POTION) == potions - 1, "a potion is drunk: %s" % hud.message_label.text)
	await pause(0.8)
	check(rows_of(s, POTION) == [potions - 1], "the open 창고 shows it: %s" % str(rows_of(s, POTION)))
	var redrawn: int = lines.keys().filter(func(line: int) -> bool: return not s._drawn.bag.has(line) or s._drawn.bag[line].scene != lines[line]).size()
	check(s._scene == scene and scroller.content.position.y == place and redrawn <= 1, "one line at most is drawn again and the list stays: %d, %s" % [redrawn, scroller.content.position.y])
	same_rows(s, "a potion")
	# A new kind, as 받기 of the offline reward gives one over the window.
	var before: String = s._count_text("bag")
	var extra: int = 0
	for id: int in range(3000, 9000):
		if not title(id).is_empty() and not w.inventory.has(title(id)) and give(id, 2): extra = id; break
	hud.refresh_inventory(w.inventory); w._update_hud("test")
	await pause(0.8)
	check(extra > 0 and not rows_of(s, extra).is_empty() and s._count_text("bag") != before, "a received kind is listed: %s -> %s" % [before, s._count_text("bag")])
	same_rows(s, "a new kind")
	for tab: String in ["consume", "etc", "equip"]:
		if not tab in s.BAG_TABS: continue
		s._set_tab("bag", tab)
		drink(); pick_up(IRON, 1)
		await pause(0.8)
		same_rows(s, tab)
	s._set_tab("bag", "all")
	# Nothing moves under a finger.
	var count: int = held(POTION)
	s._pressed_line.bag = 0
	check(drink(), "another is drunk"); await pause(0.8)
	check(rows_of(s, POTION) == [count], "the line under the finger stays")
	s._pressed_line.bag = -1
	await pause(0.8)
	check(rows_of(s, POTION) == [count - 1], "and follows once the finger is up")
	# A window that opens over this one (or the app losing focus) takes the finger.
	var line: int = s._drawn.bag.keys().min()
	var button: Node2D = null
	for node: Node in s._drawn.bag[line].scene.find_children("*", "", true, false):
		if node.has_meta("source_button") and (node.get_meta("source_button") as Object).has_meta("source_drag_forward"): button = node.get_meta("source_button"); break
	if check(button != null, "a button of the list"):
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		var area: Control = button.get("_input_area")
		touch.position = area.get_global_transform_with_canvas() * (area.size * 0.5)
		for lost: bool in [false, true]:
			check(ui._native_buttons.route(touch, touch.position, [button]).get("handled", false) and int(s._pressed_line.bag) >= 0, "a finger goes down on the list")
			count = held(POTION)
			check(drink(), "one is drunk under it"); await pause(0.8)
			check(rows_of(s, POTION) == [count], "the line under the finger stays still")
			if lost: ui._cancel_native_buttons()
			else:
				var drag := InputEventScreenDrag.new()
				drag.position = touch.position; drag.relative = Vector2(0, 40)
				ui._native_buttons.route(drag, drag.position, [])
				var up := InputEventScreenTouch.new()
				up.position = touch.position
				ui._native_buttons.route(up, up.position, [])
			await pause(1.2)
			check(rows_of(s, POTION) == [count - 1] and int(s._pressed_line.bag) < 0, "%s the list follows the bag again: %s, %d" % ["after the finger was taken" if lost else "after the finger went up", rows_of(s, POTION), count - 1])
			if not is_instance_valid(button) or not button.is_visible_in_tree(): break
	# What is in the cart keeps its slots, and a finger on one its press.
	if check(s._cart_ready, "the cart is there"):
		var at: int = s._rows.bag.find(s._rows.bag.filter(func(row: Dictionary) -> bool: return row.name == title(IRON))[0])
		s._cart_staged(2, "bag", s._rows.bag[at], int(s._rows.bag[at].count), s._cart_ticket)
		var slots: Node = s.cart._slot
		check(is_instance_valid(slots), "iron is in the cart")
		drink(); await pause(0.8)
		check(s.cart._slot == slots and not slots.is_queued_for_deletion() and rows_of(s, POTION) == [held(POTION)], "another item leaves the cart as it is")
	evidence["warehouse"] = [others, s._rows.bag.size(), s._count_text("bag")]
	# The last of the worn arrows is shot behind the window.
	var arrow: String = ""
	for id: String in AMMO._items():
		if str(AMMO._items()[id].family) == "화살" and not w._find_catalog_item_record(str(AMMO._items()[id].name)).is_empty(): arrow = str(AMMO._items()[id].name); break
	w.equipped_items["weapon"] = {"name": "시험 활", "type": "활", "slot": "weapon", "instance_id": ""}
	w.inventory[arrow] = 2; w.equipped_ammo = arrow; w.ammo_unequipped = false
	w._invalidate_equipment_static(); w._update_hud("test"); await pause(0.8)
	check(str(hud.character_state.weapon_ammo) == arrow and s._rows.bag.any(func(row: Dictionary) -> bool: return row.name == arrow), "the worn arrows are listed: %s, %s" % [arrow, hud.character_state.weapon_ammo])
	w.inventory.erase(arrow); w._update_hud("test"); await pause(0.8)
	check(not s._rows.bag.any(func(row: Dictionary) -> bool: return row.name == arrow), "the last arrow leaves the list")
	s._close_requested()
	for i: int in 3: await process_frame
	# Opened again with one more, then back to the amount of the last opening.
	give(POTION, 1); w._update_hud("test")
	hud.open_warehouse()
	for i: int in 6: await process_frame
	check(rows_of(s, POTION) == [held(POTION)], "opened again it shows the bag")
	check(drink(), "one is drunk again"); await pause(0.8)
	check(rows_of(s, POTION) == [held(POTION)], "and follows it: %s, %d" % [rows_of(s, POTION), held(POTION)])
	s._close_requested()
	for i: int in 3: await process_frame

func detail() -> void:
	var bag: Object = hud.lineage_inventory_ui
	while held(POTION) > 2: if not drink(): break
	if not check(held(POTION) == 2, "two potions are left"): return
	w._update_hud("test")
	hud.toggle_inventory()
	for i: int in 6: await process_frame
	var shown: String = reference(POTION)
	bag._select_item(shown)
	check(bag.open_item_info(shown) and ui.item_tooltip_is_open(), "the detail opens")
	check(drink() and held(POTION) == 1, "one is drunk"); w._update_hud("test")
	for i: int in 3: await process_frame
	check(ui.item_tooltip_is_open() and bag.selected_item == shown, "the detail of what is left stays")
	check(drink() and held(POTION) == 0, "the last one is drunk"); w._update_hud("test")
	for i: int in 3: await process_frame
	check(not ui.item_tooltip_is_open() and not bag.item_tooltip_open and bag.selected_item.is_empty(), "the detail closes with the last one")
	check(ui.inventory_is_open(), "the bag stays open")
	evidence["detail"] = shown
	hud.toggle_inventory()
	for i: int in 3: await process_frame

## Arrows in a quick slot: a plain shot, without any other publish.
func arrows() -> void:
	var arrow: String = ""
	for id: String in AMMO._items():
		if str(AMMO._items()[id].family) == "화살" and not w._find_catalog_item_record(str(AMMO._items()[id].name)).is_empty(): arrow = str(AMMO._items()[id].name); break
	w.equipped_items["weapon"] = {"name": "시험 활", "type": "활", "slot": "weapon", "instance_id": ""}
	w.inventory[arrow] = 7654; w.equipped_ammo = arrow; w.ammo_unequipped = false
	w._invalidate_equipment_static()
	w._update_hud("test")
	var without: int = Time.get_ticks_usec()
	for i: int in 50: w._refresh_ammo_counters()
	evidence["counter_usec_without_a_slot"] = (Time.get_ticks_usec() - without) / 50
	w._on_quickslot_assignment_requested(1, "item", arrow)
	w._update_hud("test")
	for i: int in 4: await process_frame
	var shown: Callable = func(count: int) -> bool: return texts(ui._coordinates).has(str(count))
	check(shown.call(7654), "the slot shows the arrows: %s" % str(w.quickslots[1]))
	var started: int = Time.get_ticks_usec()
	for i: int in 3: check(w._consume_weapon_ammo(), "a shot")
	evidence["shot_usec"] = (Time.get_ticks_usec() - started) / 3
	started = Time.get_ticks_usec()
	for i: int in 50: w._refresh_ammo_counters()
	evidence["counter_usec_with_a_slot"] = (Time.get_ticks_usec() - started) / 50
	for i: int in 2: await process_frame
	check(int(w.inventory[arrow]) == 7651 and shown.call(7651) and not shown.call(7654), "three shots later it shows three less")

func target(life: int) -> TwilightMonster:
	var monster: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	w.monsters_root.add_child(monster)
	monster.setup({"name": "대상", "lv": 1, "hp": life, "atk": 0, "ac": 0, "mr": 0, "sprite_id": "", "exp": 0}, w.player, w, null)
	monster.set_process(false); monster.set_physics_process(false)
	monster.global_position = w.player.global_position + Vector2(40, 0)
	return monster

func hits() -> void:
	var catalog: Object = w.original_skills.catalog
	var bow: Dictionary = w.catalog_db["아이템"].filter(func(row: Dictionary) -> bool: return row.get("slot") == "weapon" and row.get("type") == "활")[0].duplicate(true)
	bow["instance_id"] = "follow-bow"
	w.item_instances["follow-bow"] = {"name": bow.name, "level": 0, "element": "fire", "element_level": 3}
	w.equipped_items = {"weapon": bow}
	w._invalidate_equipment_static()
	catalog.schools["요정"] = "fire"
	catalog.learned[str(catalog.record_for("엘리멘탈 웨폰").id)] = 1
	w.original_skills.local_runtime._elemental_weapon_key = []
	var extra: int = 0
	var landed: int = 0
	for life: int in [2000000000, 20]:
		var monster: TwilightMonster = target(life)
		for i: int in 30 if life > 20 else 1:
			w.rng.seed = 7000 + i
			hud.log_history.clear()
			var before: int = monster.damage_hit_count
			var hp: int = monster.hp
			w._resolve_normal_attack(monster, "ranged", -2, {}, 0)
			if monster.damage_hit_count == before: continue
			var line: Array = hud.log_history.filter(func(text: String) -> bool: return "거리 피해" in text)
			if not check(line.size() == 1, "one line for a hit"): return
			landed += 1
			var told: int = int(str(line[0]).get_slice("에게 ", 1).get_slice(" ", 0))
			if told != monster.last_damage_amount or not monster.dead and told != hp - monster.hp: extra += 1
	check(landed >= 20 and extra == 0, "the log tells the number over the monster: %d of %d hits differ" % [extra, landed])
	evidence["hits"] = landed
