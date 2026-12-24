extends "res://tests/native_complex_card_boxes_main_test.gd"
## Phone report 2026-12-23 "성장패키지 (다단상자) 아직 구성 안된것 같은데??".
## Ten boxes on sale outside the Package tab could be bought but refused to
## open ("사용할 수 없는 물품입니다"), or an inner box did: their contents are
## dated items (removed_items523) and only Package tab boxes kept them. Seven
## boxes also lacked their original 수호석 / 숙련 옵션 변경 티켓 rows
## (cash_box_removed523). Actual Main with the original 523 pack:
## 1. no listed offer holds a refused item at any depth, and none lacks
##    수호석 or the ticket;
## 2. 빛나는 성장 패키지's box by real touches: bag slot twice, the 수호석 row, 보상
##    받기; what it gave survives a reload.
## 3. those offers are bought for their own price and opened to the end; every
##    choice of every selection box in them is claimed once, each opening
##    spends one box and gives something;
## 4. a 수호석 row adds its original amount to the 수호석 wallet the guardian
##    growth pays from, a ticket row to the tickets the mastery screen counts;
## 5. what else went back to the boxes on 2026-12-23 works as the original:
##    every 수련의 서 adds its mastery points from the bag, 기사단의 증표 pays
##    its 17 permanent crafts, the 카탈리스트 and 염령의 장갑 are worn, each
##    속성 무기 강화 주문서 (각인) raises its element on a weapon.
## Without the pack: SKIPPED.
const MARKER := "MARKET_BOX_CONTENTS_OPEN_RESULT"
const PK = preload("res://scripts/shop/source523_cash_packages.gd")
const ITEM_RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const SELECT = preload("res://scripts/shop/source523_cash_select.gd")
const STONE := 147672
const TICKET := 184652
const REFUSED_BEFORE: Array[int] = [111424, 111434, 111693, 111444, 111561, 111464, 111474, 111571, 111494, 112032]
const STONE_OFFERS: Array[int] = [59343, 68081, 105618, 98388, 91974, 110853, 111424]
## Offers whose boxes give 상급 수련의 서, 카탈리스트, 염령의 장갑 and the
## 속성 무기 강화 주문서 (각인) and 그랑카인의 신탁서.
const RETURNED_OFFERS: Array[int] = [80633, 92642, 68664, 65142, 98538]
const ORACLE := 352344
const ORACLE_BOX := 366174
const ELEMENT_BOX := 175632
const ELEMENT_SCROLLS: Dictionary = {175582:"earth", 175592:"water", 175602:"fire", 175612:"wind"}
const BOOK_BOXES: Array[int] = [168703, 267844, 267854]
const TOKEN := 215394
const TOKEN_BOX := 365071
const TOKEN_RECIPE := "patch523:139084"
## Box -> the equipment row it gives.
const WORN: Dictionary = {292902:289062, 292892:289072, 292882:289322, 188734:619, 6841:6131}
## 고급 상점 주화, the payment of the 고급 상점 offers.
const STORE_COIN := 274954
var opened: Dictionary = {}
var given: Dictionary = {}
var unopened: Array = []

func run() -> void:
	if not SRC.identity().get("source_sha256") == SRC.SOURCE_SHA or not IMG.selection_status().get("ready", false):
		print(MARKER, " ", JSON.stringify(PRESENCE.skipped({"checks": 0, "failures": []}, false, "private 523 definitions and image pack not configured")))
		quit(0)
		return
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if ck(QA.enter_game(world, "기사"), "real Main enters with the original pack"):
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		world._clear_monsters()
		world._clear_drops()
		world.level = 90
		await _frames(10)
		_listed_offers()
		await _touch_case()
		for offer: int in REFUSED_BEFORE + STONE_OFFERS + RETURNED_OFFERS:
			if not picked.has(offer): await _buy_and_open(offer)
		ck(unopened.is_empty(), "no box or choice is refused: %s" % [unopened.slice(0, 8)])
		_original_rows()
		await _books()
		await _token()
		_worn()
		await _elements()
		await _oracle()
	world.queue_free()
	await _frames(2)
	print(MARKER, " ", JSON.stringify({"checks": checks, "failures": failures, "offers": picked, "boxes": opened.size(), "given": given}))
	quit(0 if failures.is_empty() else 1)

func _frames(count: int) -> void:
	for i: int in count: await process_frame

func _goods(offer: int) -> Array:
	return Array(PK._install_products(world.source_shop.catalog, offer, true))

## 1. Every offer the shop lists, at any depth.
func _listed_offers() -> void:
	var offers: int = 0
	var blocked: Array = []
	var lacking: Array = []
	for offer: int in PK.displayed_purchases(world.source_shop.catalog):
		if not world.source_shop.served_here(offer): continue
		offers += 1
		var stack: Array = _goods(offer)
		var seen: Dictionary = {}
		while not stack.is_empty():
			var id: int = stack.pop_back()
			if seen.has(id): continue
			seen[id] = true
			if ITEM_RETIRED.item(id) or RETIRED.item(id): blocked.append([offer, id, PK.label(id)])
			var spec: Dictionary = PK.definition(id)
			if spec.get("kind") == "gotcha": continue
			for entry: Dictionary in spec.get("entries", []): stack.append(int(entry.item_class_id))
			for entry: Dictionary in spec.get("removed_entries", []):
				if int(entry.item_class_id) in [STONE, TICKET, TOKEN, ORACLE] + WORN.values() + ELEMENT_SCROLLS.keys() or not PK.mastery_spec(int(entry.item_class_id)).is_empty(): lacking.append([offer, id])
	ck(offers > 50, "the shop lists its original offers: %d" % offers)
	ck(blocked.is_empty(), "no listed offer holds a refused item: %s" % [blocked.slice(0, 8)])
	ck(lacking.is_empty(), "no listed offer lacks a returned row: %s" % [lacking.slice(0, 8)])

## 3. One purchase, opened to the end.
func _buy_and_open(offer: int) -> void:
	if not world.source_shop.served_here(offer):
		ck(false, "offer %d is listed" % offer)
		return
	world.inventory["다이아"] = 1000000
	world.inventory["마일리지"] = 100000000
	world.inventory["명예 코인"] = 100000000
	world.gold = 2000000000
	if _amount(STORE_COIN) < 5000: _issue(STORE_COIN, 5000)
	var before: Dictionary = world.inventory.duplicate()
	var bought: Dictionary = world.source_shop.buy(offer, 1, 1)
	if not ck(bought.get("ok", false), "offer %d is bought: %s" % [offer, bought.get("reason", "")]): return
	picked.append(offer)
	var boxes: Array = _gained(before)
	ck(not boxes.is_empty(), "offer %d delivers its box" % offer)
	await _open_all(boxes, 1)

func _gained(before: Dictionary) -> Array:
	var names: Array = []
	for name: String in world.inventory:
		if int(world.inventory[name]) > int(before.get(name, 0)): names.append(name)
	return names

func _owner() -> Node:
	for node: Node in world.get_children():
		if node.get_script() == SELECT and not node.is_queued_for_deletion(): return node
	return null

func _open_all(names: Array, depth: int) -> void:
	if depth > 8:
		ck(false, "boxes end within 8 levels: %s" % [names])
		return
	for name: String in names:
		var id: int = PK.definition_id_of(world, name)
		if opened.has(id) or not PK.is_package(id): continue
		opened[id] = PK.label(id)
		var spec: Dictionary = PK.definition(id)
		var bag: Dictionary = world.inventory.duplicate(true)
		var instances: Dictionary = world.item_instances.duplicate(true)
		var choices: int = PK.options(spec, PK.current_class(world)).size() if spec.kind == "select" else 1
		if choices == 0: unopened.append([id, PK.label(id), "no choice"])
		for index: int in choices:
			world.inventory = bag.duplicate(true)
			world.item_instances = instances.duplicate(true)
			world.mark_ownership_changed()
			var held: int = int(world.inventory.get(name, 0))
			var cards: int = _card_count()
			world.hud.message_label.text = ""
			await world._activate_inventory_input(name)
			await _frames(2)
			var row: Dictionary = {}
			if spec.kind == "select":
				var owner: Node = _owner()
				if owner == null:
					unopened.append([id, PK.label(id), "no selection window", world.hud.message_label.text])
					break
				row = owner.original_rows()[index]
				if not owner.claim_entity(int(row.entity_id)): unopened.append([id, PK.label(id), row.name, world.hud.message_label.text])
				await _frames(2)
			var gained: Array = _gained(bag)
			if int(world.inventory.get(name, 0)) != held - 1 or gained.is_empty() and _card_count() == cards and not world.hud.is_card_reveal_busy():
				unopened.append([id, PK.label(id), row.get("name", ""), world.hud.message_label.text])
			await _settle()
			await _open_all(gained, depth + 1)

## A card result shown by the last box is closed before the next one.
func _settle() -> void:
	for i: int in 60:
		if not world.hud.is_card_reveal_busy(): break
		world.hud._close_workspace()
		await process_frame

func _stones() -> int:
	return int(world.inventory.get("수호석", 0))

func _tickets() -> int:
	return int(world.weapon_mastery.balance(1814))

## 4. Every 수호석 / ticket row of those boxes, in its original amount.
func _original_rows() -> void:
	for id: int in opened:
		var spec: Dictionary = PK.definition(id)
		if spec.get("kind") == "gotcha": continue
		for entry: Dictionary in spec.get("entries", []):
			var item: int = int(entry.item_class_id)
			if not item in [STONE, TICKET]: continue
			var box: String = str(PK.box_record(world, id).get("name", ""))
			world.inventory[box] = 1
			var before: Array = [_stones(), _tickets()]
			var result: Dictionary = PK.open(world, box, [entry])
			var amount: int = int(entry.amount)
			var added: Array = [_stones() - before[0], _tickets() - before[1]]
			ck(result.get("ok", false) and amount > 0 and added == ([amount, 0] if item == STONE else [0, amount]), "%s gives %s ×%d: %s %s" % [PK.label(id), PK.label(item), amount, added, result.get("reason", "")])
			given["%s · %s" % [PK.label(id), PK.label(item)]] = amount
			world.inventory.erase(box)
	ck(given.keys().any(func(key: String) -> bool: return key.ends_with("수호석")), "수호석 rows were given: %s" % [given])
	ck(given.keys().any(func(key: String) -> bool: return key.ends_with("티켓")), "ticket rows were given: %s" % [given])

func _row(box: int, item: int) -> Dictionary:
	for entry: Dictionary in PK.definition(box).get("entries", []):
		if int(entry.item_class_id) == item: return entry
	return {}

func _give(box: int, entry: Dictionary) -> Dictionary:
	var name: String = str(PK.box_record(world, box).get("name", ""))
	world.inventory[name] = 1
	return PK.open(world, name, [entry])

## 5. Every book of the three 수련의 서 boxes, taken and used from the bag.
func _books() -> void:
	var used: Dictionary = {}
	for box: int in BOOK_BOXES:
		for entry: Dictionary in PK.definition(box).get("entries", []):
			var id: int = int(entry.item_class_id)
			var spec: Dictionary = PK.mastery_spec(id)
			var weapon: int = int(world.weapon_mastery.core.normalize_weapon(int(spec.get("weapon_type", 0))))
			var before: Dictionary = world.inventory.duplicate()
			var result: Dictionary = _give(box, entry)
			var book: Array = _gained(before).filter(func(name: String) -> bool: return PK.definition_id_of(world, name) == id)
			if not ck(result.get("ok", false) and book.size() == 1 and weapon > 0, "%s gives %s: %s" % [PK.label(box), PK.label(id), result.get("reason", "")]): continue
			var points: int = int(world.weapon_mastery.core.record(world.weapon_mastery.state, weapon).points)
			await world._activate_inventory_input(book[0])
			await _frames(1)
			ck(int(world.weapon_mastery.core.record(world.weapon_mastery.state, weapon).points) == points + int(spec.points) and not world.inventory.has(book[0]), "%s adds %d points: %s" % [PK.label(id), int(spec.points), world.hud.message_label.text])
			used[id] = int(spec.points)
	ck(used.size() == 45, "all 45 books are used: %d" % used.size())

## 기사단의 증표 from its box pays the first of its original crafts in the
## original 제작 window by real touches.
func _token() -> void:
	var before: int = _amount(TOKEN)
	var rows: Array = PK.definition(TOKEN_BOX).get("entries", []).filter(func(entry: Dictionary) -> bool: return int(entry.amount) == 100000)
	if not ck(rows.size() == 1, "기사단의 증표 행운 상자 holds its original rows"): return
	var result: Dictionary = _give(TOKEN_BOX, rows[0])
	if not ck(result.get("ok", false) and _amount(TOKEN) == before + 100000, "it gives the original stack: %d -> %d %s" % [before, _amount(TOKEN), result.get("reason", "")]): return
	var recipes: Dictionary = world.patch523_equipment.recipes
	var payers: Array = recipes.keys().filter(func(id: String) -> bool:
		var used: Array = recipes[id].get("materials", []).duplicate()
		for slot: Dictionary in recipes[id].get("material_slots", []): used.append_array(slot.candidates)
		return used.any(func(row: Dictionary) -> bool: return int(row.get("source_id", 0)) == TOKEN))
	given["증표 제작"] = payers.size()
	if not ck(payers.size() >= 17 and payers.has(TOKEN_RECIPE), "its permanent original crafts are listed: %d" % payers.size()): return
	# The craft's other original materials.
	if not ck(INV.commit(world, [{"item_class_id":3672, "amount":30, "bless_raw":1, "enchant":0}, {"item_class_id":549, "amount":25, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog"}), "the other materials are held: %s" % world.hud.message_label.text): return
	world.gold = 2000000000
	var held: int = _amount(TOKEN)
	var crafts: int = world.crafting_log.size()
	world.hud._close_workspace()
	await _frames(4)
	world.hud._navigate("crafting")
	await _frames(12)
	world.hud.original_main_ui_controller._production_window.select_recipe(TOKEN_RECIPE)
	await _frames(6)
	await _touch_button("_craft_requested")
	for page: int in 3:
		if _source_button(world.hud, "_accept") != null: await _touch_button("_accept")
	await _frames(20)
	ck(_amount(TOKEN) == held - 100000 and world.crafting_log.size() == crafts + 1, "a craft spends 100000 증표: %d -> %d %s" % [held, _amount(TOKEN), world.hud.message_label.text])
	world.hud._close_workspace()

func _touch_button(method: String) -> void:
	var target: Control = _source_button(world.hud, method)
	if ck(target != null, "%s is on the screen: %s" % [method, world.hud.message_label.text]): tap(point(target))
	await _frames(8)

func _source_button(node: Node, method: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = _source_button(child, method)
		if found != null: return found
	return null

func _worn() -> void:
	for box: int in WORN:
		var id: int = int(WORN[box])
		var entry: Dictionary = _row(box, id)
		if not ck(not entry.is_empty(), "box %d holds %s" % [box, PK.label(id)]): continue
		var before: Array = world.item_instances.keys()
		var result: Dictionary = _give(box, entry)
		var made: Array = world.item_instances.keys().filter(func(uid: Variant) -> bool: return not uid in before)
		if not ck(result.get("ok", false) and made.size() == 1, "%s gives one %s: %s" % [PK.label(box), PK.label(id), result.get("reason", "")]): continue
		var name: String = str(world.item_instances[made[0]].name)
		var slot: String = "gloves" if id in [619, 6131] else "catalyst"
		world.equipped_items.erase(slot)
		var ability: String = "INT" if id == 289322 else "DEX" if id == 289072 else "STR"
		var bare: int = int(world._equipment_attribute_bonus(ability))
		world._equip_reference_in_slot(name + "@@@" + str(made[0]), slot)
		ck(str(world.equipped_items.get(slot, {}).get("instance_id", "")) == str(made[0]), "%s is worn in %s" % [name, slot])
		ck(int(world._equipment_attribute_bonus(ability)) == bare + 1, "%s adds 1 %s" % [name, ability])

## 그랑카인의 신탁서 out of its box is the original stack, and its original 30
## minute buff runs from the bag.
func _oracle() -> void:
	var entry: Dictionary = _row(ORACLE_BOX, ORACLE)
	if not ck(not entry.is_empty() and int(entry.amount) == 1, "the box holds %s ×1" % PK.label(ORACLE)): return
	var held: int = _amount(ORACLE)
	var result: Dictionary = _give(ORACLE_BOX, entry)
	if not ck(result.get("ok", false) and _amount(ORACLE) == held + 1, "it gives the original stack: %s" % result.get("reason", "")): return
	var proof: Dictionary = _proof(ORACLE)
	var running: Dictionary = world.active_item_buffs.duplicate()
	await world._activate_inventory_input(str(proof.name) + "@@@" + str(proof.uid))
	await _frames(2)
	var started: Array = world.active_item_buffs.keys().filter(func(key: String) -> bool: return not running.has(key))
	ck(_amount(ORACLE) == held and started.size() == 1 and is_equal_approx(float(world.active_item_buffs[started[0]].get("duration", 0)), 1800.0),
		"it runs 30 minutes for one: %s %s" % [started, world.hud.message_label.text])

## Each scroll of the selection box, used from the bag in the original window.
func _elements() -> void:
	for id: int in ELEMENT_SCROLLS:
		var entry: Dictionary = _row(ELEMENT_BOX, id)
		if not ck(not entry.is_empty() and int(entry.amount) == 2, "the box holds %s ×2" % PK.label(id)): continue
		var held: int = _amount(id)
		var result: Dictionary = _give(ELEMENT_BOX, entry)
		if not ck(result.get("ok", false) and _amount(id) == held + 2, "it gives the original stack of %s: %s" % [PK.label(id), result.get("reason", "")]): continue
		var weapons: Array = world.item_instances.keys()
		if not _issue(27, 1): continue
		weapons = world.item_instances.keys().filter(func(uid: Variant) -> bool: return not uid in weapons)
		var weapon: String = str(world.item_instances[weapons[0]].name) + "@@@" + str(weapons[0])
		var proof: Dictionary = _proof(id)
		world.gold = 2000000000
		world.hud._close_workspace()
		await _frames(2)
		await world._activate_inventory_input(str(proof.name) + "@@@" + str(proof.uid))
		await _frames(4)
		var window: RefCounted = world.hud._original_enchant_window()
		if not ck(window != null and window.select_target(weapon).get("ok", false), "%s opens the enhancement window for the weapon: %s" % [PK.label(id), world.hud.message_label.text]): continue
		# The first seed under the original 30% chance.
		var rng := RandomNumberGenerator.new()
		for seed: int in range(1, 100):
			rng.seed = seed
			if rng.randf_range(0.0, 100.0) < 30.0:
				world.rng.seed = seed
				break
		window._enchant_requested()
		await _frames(2)
		var made: Dictionary = world.item_instances.get(weapons[0], {})
		ck(str(made.get("element", "")) == str(ELEMENT_SCROLLS[id]) and int(made.get("element_level", 0)) == 1 and _amount(id) == held + 1, "%s gives the weapon its element for one scroll: %s %s" % [PK.label(id), made.get("element", ""), world.hud.message_label.text])
	world.hud._close_workspace()

## 2. 빛나는 성장 패키지's 성장 지원품 선택 상자 by touch.
func _touch_case() -> void:
	const BOX := 362693
	var box: String = str(PK.box_record(world, BOX).get("name", ""))
	world.inventory[box] = 1
	world.mark_ownership_changed()
	await _frames(2)
	world._update_hud()
	world.hud.refresh_inventory(world.inventory)
	world.hud.toggle_inventory()
	await _frames(3)
	var hits: Dictionary = world.hud.original_main_ui_controller._inventory_view._hits
	var slot: Array = hits.keys().filter(func(key: Variant) -> bool: return str(key).get_slice("@@@", 0) == box)
	if not ck(slot.size() == 1, "the bag shows the box: %s" % [hits.keys()]): return
	world.hud.pointer_transfer.reset_tap_history()
	world.hud.lineage_inventory_ui.disarm_item_action()
	for touch: int in 2: tap(point(hits[slot[0]].control))
	await _frames(3)
	var model: RefCounted = _model()
	if not ck(model != null and model.is_open(), "two bag touches open the original 선택 보상 window: %s" % world.hud.message_label.text): return
	var stone: Array = model._rows.filter(func(row: Dictionary) -> bool: return int(row.item_class_id) == STONE)
	ck(model._rows.size() == PK.definition(BOX).entries.size() and stone.size() == 1, "every original choice is listed: %s" % [model._rows.map(func(row: Dictionary) -> String: return "%s ×%d" % [row.name, row.amount])])
	if stone.is_empty() or not _pick(int(stone[0].entity_id)): return
	await _frames(2)
	await _press("Btn_OK")
	await _frames(4)
	ck(_stones() == int(stone[0].amount) and not world.inventory.has(box), "보상 받기 spends the box and adds 수호석 ×%d: %d" % [int(stone[0].amount), _stones()])
	world._load_game(true)
	await _frames(2)
	ck(_stones() == int(stone[0].amount) and not world.inventory.has(box), "the reward survives a reload")
	world.hud._close_workspace()
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.level = 90
	await _frames(4)
