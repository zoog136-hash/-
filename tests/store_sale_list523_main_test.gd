extends "res://tests/original_trade_actions_main_audit.gd"
## The merchant's sale list (Store_Sell, 모두 팔기) by real touches on actual
## Main with the 523 pack: gear, a dropped stack and older units kept by count
## on one list, the counts, taking a row off, the page row, one question with
## every item and the total, one save, a refused write and a reload. Also the
## 전체 tab at opening, used/all slots, 명예 코인 and the purchase text.
const NEARBY := preload("res://tests/hud_pickup_nearby_test.gd")
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
const SHARD := 111573 # [재료] 영혼석 파편 (각인)
const LONG_NAME := 131251 # 흑정령의 수정 (쉐도우 콤비네이션)(각인), 10,000,000 adena each
const LOAD := "검증 짐" # one point each, only in _weight_line
const ORIGIN := {"kind":"store_sale_list_test", "initial_level_origin":"twilight_debug_default_zero"}
var pack_ran: bool = false
var store: RefCounted

func run() -> void:
	root.size = Vector2i(2000, 897) if "--shots=" in "".join(OS.get_cmdline_user_args()) else Vector2i(1280, 720)
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await frames(10)
	if check(QA.enter_game(world, "기사"), "normal Main entry") and PRESENCE.definitions():
		await QA.wait_for_aden_source(self, world)
		await frames(10)
		ui = world.hud.original_main_ui_controller
		await _exercise()
		pack_ran = true
	print("STORE_SALE_LIST_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "metrics":metrics}, pack_ran, "sale list by real touches")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _supply(id: int, amount: int) -> void:
	check(SUPPLY.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], ORIGIN), "%d of #%d" % [amount, id])
	world._refresh_inventory_hud()
	await _save_worker()

func _loot(id: int) -> void:
	var helper: SceneTree = NEARBY.new()
	var entry: Dictionary = helper.proven_entry(id)
	helper.free()
	var view: Button = world._spawn_ground_drop(str(entry.item_name), world.player.global_position, 1, "", DROPS.ground_metadata(entry))
	view.visible_since = Time.get_ticks_msec() - 1000
	check(world._collect_ground_drop(view), "picked up #%d" % id)
	await _save_worker()

func _npc(word: String, action: String = "") -> String:
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if npc.has("source523_earth_object_class_id") and (str(npc.name).contains(word) if action.is_empty() else action in npc.get("source523_actions", []) and not "shop" in npc.get("source523_actions", [])): return str(npc.id)
	return ""

func _open(npc: String, label: String) -> bool:
	world.hud._close_workspace()
	await frames(4)
	var started: int = Time.get_ticks_usec()
	world.hud.open_npc_shop(npc)
	metrics["open_us " + label] = Time.get_ticks_usec() - started
	store = ui._store_window
	metrics["frames to the bag " + label] = 0
	var longest: int = 0
	while store != null and store._loading and int(metrics["frames to the bag " + label]) < 600:
		metrics["frames to the bag " + label] += 1
		started = Time.get_ticks_usec()
		await process_frame
		longest = maxi(longest, Time.get_ticks_usec() - started)
	metrics["longest_us " + label] = longest
	await frames(12)
	return check(not npc.is_empty() and store != null and store.is_open(), label + " opens: " + ("" if store == null or store.is_open() else str(store.last_result).left(400)))

func _tap_item(item: String, id: String = "") -> void:
	var at: int = _exact_bag_index(store, item, id)
	if check(at >= 0, "%s is in the bag grid" % item): await _hit(await _bag_slot(store, at), item)
	await frames(3)

func _keys(count: int) -> void:
	for digit: String in str(count): await _hit(_calc_button(store.calculator, "Nd_Keypad/Btn_No_" + digit), "key " + digit)
	await _hit(_calc_button(store.calculator, "Btn_Select"), "확인")
	await frames(3)

func _node(offset: int) -> Node2D:
	return store.sell_list.scene.source_nodes[offset]

func _button(offset: int) -> Control:
	return _node(offset).get_meta("source_button")._input_area

func _row_text(index: int) -> Array:
	var out: Array = []
	for suffix: String in ["Label_Name", "Label_Price_1" if index == 0 else "Label_Price"]:
		var found: Dictionary = store.NamedTree.locate(store.sell_list.scene, store.sell_list.out, "Nd_List_%d/%s" % [index + 1, suffix])
		var node: Node2D = found.player.source_nodes[found.offset]
		out.append(str(node.get_meta("source_text").original_options.text) if node.is_visible_in_tree() else "")
	return out

## The ring on an item's bag slot.
func _marked(item: String, id: String) -> bool:
	var at: int = _exact_bag_index(store, item, id)
	var kept: Dictionary = store._line_pool[at / 4]
	var found: Dictionary = store.NamedTree.locate(kept.scene, kept.out, "Nd_Slot/%s/Sp_Select" % store.SET_SLOTS[at % 4])
	return found.player.source_nodes[found.offset].is_visible_in_tree()

func _cost() -> String:
	var cart: Node2D = store.sell_list.scene.project_player([66852]).player
	return str(cart.source_nodes[220].get_meta("source_text").original_options.text) if cart.is_visible_in_tree() else ""

func _label(suffix: String) -> Node2D:
	var found: Dictionary = store.NamedTree.locate(store.sell_list.scene, store.sell_list.out, suffix)
	return found.player.source_nodes[found.offset]

func _name_ends() -> float:
	var node: Node2D = _label("Nd_List_1/Label_Name")
	var text: Node = node.get_meta("source_text")
	return node.position.x + node.scale.x * store.SellList.Metrics.width(text.original_font, str(text.original_options.text), int(text.original_options.fontSize))

func _price_starts() -> float:
	var node: Node2D = _label("Nd_List_1/Label_Price_1")
	var text: Node = node.get_meta("source_text")
	return node.position.x - store.SellList.Metrics.width(text.original_font, str(text.original_options.text), int(text.original_options.fontSize))

func _tap_row(index: int) -> void:
	var found: Dictionary = store.NamedTree.locate(store.sell_list.scene, store.sell_list.out, "Nd_List_%d/Label_Name" % [index + 1])
	await tap((found.player.source_nodes[found.offset] as Node2D).get_global_transform_with_canvas().origin + Vector2(20, 0))
	await frames(3)

func _dialog() -> Control:
	var open: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	return open if is_instance_valid(open) and not open.is_queued_for_deletion() else null

func _shot(label: String) -> void:
	for arg: String in OS.get_cmdline_user_args(): if arg.begins_with("--shots="):
		await frames(12)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))

func _exercise() -> void:
	world.level = 85
	world.gold = 100000000
	var shard: String = str(world.source_item_definition(SHARD).native_record.name)
	var boots: String = str(world.source_item_definition(BOOTS).native_record.name)
	for turn: int in 3: await _loot(BOOTS)
	await _supply(SHARD, 1500)
	world.inventory[shard] = _count(shard) + 30
	world.mark_ownership_changed()
	var unit: int = int(world.source_shop.buy_list_price(SHARD, 1).unit)
	var price: int = int(world.source_shop.buy_list_price(BOOTS, 1).unit)
	var pieces: Array = _ids(boots)
	var stack: String = _ids(shard)[0]
	if not await _open(_npc("잡화상인"), "general"): return
	check(store._tab == "all" and not store.bag_rows().is_empty(), "the 전체 tab is open")
	var label: Dictionary = store.NamedTree.locate(store._scene, store._last_out, store.P_BAG + "Nd_Number/Label_Count")
	var shown: String = str(label.player.source_nodes[label.offset].get_meta("source_text").original_options.text)
	check(shown == "%d/312" % world.inventory_automation.maintenance.schedule_occupied_slots(true), "used and all slots: " + shown)
	check(not store.sell_list.shown() and store.order.scene.source_nodes[66288].visible, "the goods list first")
	await _shot("b1b_goods")
	# A list of three kinds.
	await _tap_item(boots, pieces[0])
	metrics["mount"] = store.last_result.get("sell_list", {})
	check(not store.calculator.is_open() and store.sell_list.lines.size() == 1 and store.sell_list.shown() and not store.order.scene.source_nodes[66288].visible and _row_text(0) == ["강철 부츠", store.price_text(price)], "a piece is listed with its price: %s" % [_row_text(0)])
	await _tap_item(shard, stack)
	if check(store.calculator.is_open() and store.calculator.maximum == 1500, "a stack asks for the count"): await _keys(5)
	check(store.sell_list.lines.size() == 2 and _row_text(1)[1] == store.price_text(5 * unit) and _row_text(1)[0].ends_with(" ×5"), "five units: %s" % [_row_text(1)])
	for step: Array in [[41540, 15], [40144, 115], [38740, 1115], [37336, 1500]]:
		await _hit(_button(step[0]), "step")
		check(int(store.sell_list.lines[1].quantity) == step[1], "+10 / +100 / +1000 / Max: %d" % int(store.sell_list.lines[1].quantity))
	await _tap_item(shard, "")
	if check(store.calculator.is_open() and store.calculator.maximum == 30, "the older units are their own row"): await _keys(20)
	check(store.sell_list.lines.size() == 3 and _row_text(2)[1] == store.price_text(20 * unit), "20 of them")
	await _shot("b1b_list")
	check(_marked(shard, "") == true and _marked(shard, stack) == true and _marked(boots, pieces[0]) == true and _marked(boots, pieces[1]) == false, "listed slots are ringed, the others are not: %s" % [[_marked(shard, ""), _marked(shard, stack), _marked(boots, pieces[0]), _marked(boots, pieces[1])]])
	check(_cost() == store.price_text(price + 1520 * unit) + " 아데나", "the sum stands in the cart: " + _cost())
	check(_label("Nd_List_3/Label_Name").get_meta("source_rgba").slice(0, 3) == store.SellList.CHOSEN_RGB and _label("Nd_List_1/Label_Name").get_meta("source_rgba").slice(0, 3) != store.SellList.CHOSEN_RGB, "the item the count buttons act on is red")
	await _hit(_button_for(store._scene, "_set_tab", ["equip"]), "장비 tab")
	await frames(3)
	check(_marked(boots, pieces[0]) == true and _marked(boots, pieces[1]) == false and store.sell_list.lines.size() == 3, "the same on another tab")
	await _hit(_button_for(store._scene, "_set_tab", ["all"]), "전체 tab")
	await frames(3)
	check(_marked(shard, stack) == true and _marked(shard, "") == true, "and back")
	await _tap_item(boots, pieces[1])
	world.hud.message_label.text = ""
	await _hit(_button(40144), "+100 on one piece")
	check(int(store.sell_list.lines[3].quantity) == 1 and str(world.hud.message_label.text).contains("강철 부츠 · 한 개씩"), "a piece says so: " + str(world.hud.message_label.text))
	await _tap_row(3)
	check(_marked(boots, pieces[1]) == false and _marked(shard, "") == true, "taken off: no ring")
	check(store.sell_list.lines.size() == 3 and store.sell_list.index_of(boots, pieces[1]) < 0, "a tap on a row takes it off")
	await _tap_item(boots, pieces[1])
	await _tap_item(boots, pieces[1])
	check(store.sell_list.lines.size() == 3, "a second tap in the bag as well")
	# One question; 취소 sells nothing.
	var total: int = price + 1520 * unit
	var before: Array = [world.gold, _count(shard), _count(boots), store.sell_list.lines.duplicate(true)]
	await _hit(_button(33372), "모두 팔기")
	await frames(4)
	if not check(_dialog() != null, "모두 팔기 asks"): return
	var text: String = "\n".join(_dialog()._pages)
	metrics["question"] = text
	check(_dialog()._pages.size() == 1 and text.contains("판매 하겠습니까?") and text.contains("3건 · 총 %s 아데나" % store.price_text(total)) and text.contains("강철 부츠 ×1 · %s" % store.price_text(price)) and text.contains("×1,520 · %s" % store.price_text(1520 * unit)) and text.find("×1,520") < text.find("강철 부츠") and not text.contains("원본"), "on one page: the total, equal items together, the dearest first: " + text)
	await _shot("b1b_question")
	await _hit(_dialog().cancel_button, "취소")
	await frames(4)
	check([world.gold, _count(shard), _count(boots), store.sell_list.lines] == before, "취소 sells nothing and keeps the list")
	# A refused write changes nothing.
	world.equipment_collections.test_save_writer = func(_path: String, _value: Dictionary) -> Error: return ERR_CANT_CREATE
	await SALE_REVIEW.confirm_sale(self, world.hud)
	world.equipment_collections.test_save_writer = Callable()
	await frames(4)
	check([world.gold, _count(shard), _count(boots), store.sell_list.lines] == before, "a refused save sells nothing: " + str(world.hud.message_label.text))
	# A locked item refuses the whole list by name.
	world._set_item_locked(boots + "@@@" + str(pieces[0]), true)
	await _hit(_button(33372), "모두 팔기")
	await frames(3)
	check(_dialog() == null and world.gold == before[0] and str(world.hud.message_label.text).contains("강철 부츠"), "a locked piece is named: " + str(world.hud.message_label.text))
	world.ui_preferences.item_locks.clear()
	# Changed under the open question: worn, then gone.
	await _hit(_button(33372), "모두 팔기")
	await frames(3)
	var worn: Dictionary = world.equipped_items.duplicate(true)
	world.equipped_items["boots"] = {"instance_id":pieces[0], "name":boots}
	await _hit(_dialog().confirm_button, "확인 while worn")
	await frames(3)
	check(world.gold == before[0] and world.item_instances.has(pieces[0]) and str(world.hud.message_label.text).contains("강철 부츠"), "a piece put on meanwhile refuses by name: " + str(world.hud.message_label.text))
	world.equipped_items = worn
	var kept: Dictionary = world.item_instances[pieces[0]]
	world.item_instances.erase(pieces[0])
	world.inventory[boots] = _count(boots) - 1
	world.mark_ownership_changed()
	await frames(4)
	check(store.sell_list.lines.size() == 2 and store.sell_list.index_of(boots, pieces[0]) < 0, "a piece that is gone leaves the list")
	world.item_instances[pieces[0]] = kept
	world.inventory[boots] = _count(boots) + 1
	world.mark_ownership_changed()
	await frames(4)
	await _tap_item(boots, pieces[0])
	await _hit(_button(33372), "모두 팔기")
	await frames(3)
	var yes: Vector2 = center(_dialog().confirm_button)
	await tap(yes)
	await tap(yes)
	await frames(6)
	await _save_worker()
	metrics["sold"] = store.last_sale
	check(world.gold == before[0] + total and _count(shard) == 10 and not world.item_instances.has(stack) and not world.item_instances.has(pieces[0]) and world.item_instances.has(pieces[1]), "all three sell for the shown total: %d %d" % [world.gold - int(before[0]), _count(shard)])
	check(store.sell_list.lines.is_empty() and not store.sell_list.shown() and store.order.scene.source_nodes[66288].visible, "the goods list is back")
	check(STACK.state_error(world.inventory, world.item_instances, world.consumable_service.export_state(), world.warehouse.snapshot(), world._ground_drops_snapshot(), world.dormant_character_items()).is_empty(), "the stack owner accepts what is left")
	# A purchase after it, with the original words.
	await _hit(_button_for(store.order.scene, "_buy_requested", [0]), "first product")
	await frames(4)
	if store.calculator.is_open(): await _keys(1)
	await _hit(store.order.scene.source_nodes[35228].get_meta("source_button")._input_area, "모두 구매")
	await frames(4)
	check(store.last_purchase.get("ok", false), "a purchase after it: " + str(world.hud.message_label.text))
	await _shot("b1b_bought")
	# The longest name of a stack the original buys, at a nine-digit price.
	await _supply(LONG_NAME, 30)
	store.refresh()
	await frames(4)
	var crystal: String = str(world.source_item_definition(LONG_NAME).native_record.name)
	await _tap_item(crystal, _ids(crystal)[0])
	await _keys(30)
	metrics["long row"] = _row_text(0)
	check(_row_text(0)[0].ends_with(" ×30") and _row_text(0)[0].begins_with("흑정령의 수정") and _row_text(0)[1] == "300,000,000" and _name_ends() < _price_starts(), "the count and the price stay whole and apart: %s" % [_row_text(0)])
	await _shot("b1b_long")
	await _tap_row(0)
	world.hud.message_label.text = ""
	# More than six: the last row turns the page.
	for turn: int in 6: await _loot(BOOTS)
	store.refresh()
	await frames(4)
	for id: String in _ids(boots): await _tap_item(boots, id)
	check(store.sell_list.lines.size() == 8 and _row_text(5)[0].begins_with("다음 (2/2)") and _row_text(2)[0] == "강철 부츠" and _row_text(3)[0].is_empty(), "eight pieces on two pages: %s" % [range(6).map(_row_text)])
	await _shot("b1b_page")
	await _tap_row(5)
	check(store.sell_list.page == 0 and _row_text(4)[0] == "강철 부츠" and _row_text(5)[0].begins_with("다음 (1/2)"), "the page row turns")
	# Three of one name: a listed piece that is +9 or blessed by now says so in
	# the list and in the refusal. (The original buys neither: they are not even
	# in this bag, so the question never holds one.)
	var ids: Array = _ids(boots)
	world.item_instances[ids[0]].level = 9
	world.item_instances[ids[1]]["bless_state"] = "blessed"
	world.mark_ownership_changed()
	await frames(4)
	check(range(3).map(func(at: int) -> String: return _row_text(at)[0]) == ["+9 강철 부츠", "축복받은 강철 부츠", "강철 부츠"], "the three are told apart: %s" % [range(3).map(_row_text)])
	check(_exact_bag_index(store, boots, ids[0]) < 0 and _exact_bag_index(store, boots, ids[1]) < 0 and _exact_bag_index(store, boots, ids[2]) >= 0, "the merchant's bag holds the plain one only")
	var purse: int = world.gold
	await _shot("b1b_enhanced")
	for step: Array in [["+9 강철 부츠", func() -> void: world.item_instances[ids[0]].level = 0], ["축복받은 강철 부츠", func() -> void: world.item_instances[ids[1]].erase("bless_state")]]:
		await _hit(_button(33372), "모두 팔기")
		await frames(3)
		check(_dialog() == null and world.gold == purse and str(world.hud.message_label.text).begins_with(step[0] + " · "), "refused as %s: %s" % [step[0], world.hud.message_label.text])
		step[1].call()
		world.mark_ownership_changed()
		await frames(4)
	check(await SALE_REVIEW.confirm_sale(self, world.hud), "all eight")
	await frames(6)
	check(_count(boots) == 0 and _ids(boots).is_empty(), "are sold")
	await _save_worker()
	var after: Array = [world.gold, _count(shard)]
	world.hud._close_workspace()
	check(world._save_game(true) == OK, "save")
	world._load_game(true)
	await frames(6)
	check([world.gold, _count(shard)] == after and _ids(boots).is_empty(), "the same after a reload")
	await _long_list(boots)
	await _weight_line(boots)
	# A merchant who only buys shows the panel from the start.
	await _loot(BOOTS)
	if await _open(_npc("", "buyback"), "buyer"):
		await _hit(_button(41540), "+10 on nothing")
		check(str(world.hud.message_label.text).contains("먼저 소지품에서"), "+10 with nothing chosen says what to do")
		check(store.sell_list.shown() and store.sell_list.lines.is_empty() and _node(33424).visible and not _node(33992).visible, "an empty list with 모두 팔기 off")
		await _tap_item(boots, _ids(boots)[0])
		check(_row_text(0)[0] == "강철 부츠" and _node(33992).visible, "and takes the piece")
		await _shot("b1b_buyer")
	# 명예 코인.
	world.inventory["명예 코인"] = 12345
	if await _open(_npc("혈맹"), "clan"):
		var coins: Node = store._coin_sprite
		while coins != null and not (coins.get("source_nodes") is Dictionary and coins.source_nodes.has(store.COIN_TEXT)): coins = coins.get_parent()
		check(coins != null and coins.is_visible_in_tree() and str(coins.source_nodes[store.COIN_TEXT].get_meta("source_text").original_options.text) == "12,345", "the coins held are shown")
		var row: Node = store._list.content.get_child(0)
		check(store._goods.all(func(entry: Dictionary) -> bool: return entry.currency == "명예 코인") and _has_texture(row, store._coin_sprite), "and priced with the coin's picture")
		await _shot("b1b_clan")

func _has_texture(node: Node, picture: Sprite2D) -> bool:
	if node is Sprite2D and node.texture == picture.texture and node.region_rect == picture.region_rect: return true
	return node.get_children().any(func(child: Node) -> bool: return _has_texture(child, picture))

## A long bag and a long list: 36 equal pieces are one line of the question, more
## kinds than it holds end in "외 N건"; the rings follow the bag as it scrolls.
func _long_list(boots: String) -> void:
	const KINDS := [131251, 119123, 138151, 138211, 3022, 31413, 372]
	for turn: int in 36: SUPPLY.commit(world, [{"item_class_id":BOOTS, "amount":1, "bless_raw":1, "enchant":0}], ORIGIN)
	for id: int in KINDS: await _supply(id, 2)
	if not await _open(_npc("잡화상인"), "general again"): return
	var total: int = 0
	for row: Dictionary in store.bag_rows():
		if row.name != boots: continue
		store._list_requested(world.hud, store._parent.get_ref(), row, store.Sellable.decide(world, row, store._diamonds))
		total += int(world.source_shop.sale_quote(boots, 1, row.instance_id).payment)
	await frames(3)
	var before: Array = _rings()
	check(before.size() >= 8 and before.all(func(pair: Array) -> bool: return pair[0] == pair[1]), "every built line carries its rings: %s" % [before])
	var bag: RefCounted = store._bag
	bag.content.position.y = bag.bottom
	await frames(4)
	var below: Array = _rings()
	check(store._shown_first > 0 and below.any(func(pair: Array) -> bool: return pair[0].has(true)) and below.any(func(pair: Array) -> bool: return pair[0].has(false)) and below.all(func(pair: Array) -> bool: return pair[0] == pair[1]), "at the end of the bag too: %s" % [below])
	bag.content.position.y = bag.top
	await frames(4)
	check(store._shown_first == 0 and _rings() == before, "and back at its top")
	await _hit(_button(33372), "모두 팔기")
	await frames(3)
	var text: String = "\n".join(_dialog()._pages)
	metrics["36 equal"] = text
	check(_dialog()._pages.size() == 1 and text.contains("36건 · 총 %s 아데나" % store.price_text(total)) and text.contains("강철 부츠 ×36 · %s" % store.price_text(total)) and text.count("강철 부츠") == 1 and not text.contains("외 "), "36 equal pieces are one line: " + text)
	await _shot("b1b_many_first")
	await _hit(_dialog().cancel_button, "취소")
	await frames(3)
	for row: Dictionary in store.bag_rows():
		if not int(world.item_instances.get(row.instance_id, {}).get("record", {}).get("source_item_class_id", 0)) in KINDS: continue
		store._list_item(2, row, store.Sellable.decide(world, row, store._diamonds), 2, store._sale_ticket)
		total += int(world.source_shop.sale_quote(row.name, 2, row.instance_id).payment)
	await _hit(_button(33372), "모두 팔기")
	await frames(3)
	text = "\n".join(_dialog()._pages)
	metrics["many kinds"] = text
	var named: int = 0
	for kind: Dictionary in store.question_rows(store.SaleBatch.quote(world, store.sell_list.lines, store._diamonds).lines): if text.replace("\n", "").contains(kind.shown): named += int(kind.lines)
	check(store.sell_list.lines.size() == 43 and _dialog()._pages.size() == 1 and text.contains("43건 · 총 %s 아데나" % store.price_text(total)) and text.ends_with("외 %d건" % (43 - named)) and named > 0, "more kinds than fit: the dearest and the rest as a number: " + text)
	await _shot("b1b_many_kinds")
	var gold: int = world.gold
	await _hit(_dialog().confirm_button, "확인")
	await frames(6)
	check(world.gold == gold + total and _ids(boots).is_empty() and store.sell_list.lines.is_empty(), "and all 43 are sold: %d of %d" % [world.gold - gold, total])
	await _save_worker()

## [shown rings, listed items] of every built bag line.
func _rings() -> Array:
	var out: Array = []
	for line: int in range(store._shown_first, store._shown_end):
		var kept: Dictionary = store._line_pool[line]
		var shown: Array = []
		var listed: Array = []
		for index: int in 4:
			var found: Dictionary = store.NamedTree.locate(kept.scene, kept.out, "Nd_Slot/%s/Sp_Select" % store.SET_SLOTS[index])
			shown.append(found.player.source_nodes[found.offset].is_visible_in_tree())
			var at: int = line * 4 + index
			listed.append(at < store._bag_rows.size() and store.sell_list.index_of(store._bag_rows[at].name, store._bag_rows[at].instance_id) >= 0)
		out.append([shown, listed])
	return out

## Above 83% of the carrying weight both carts say 행동불가, and neither does for a
## character who attacks at any weight (헤라클레스 learned). The bag is really
## that heavy: a sheet written by hand went back to the bag's own weight when the
## HUD published between the two reads.
func _weight_line(boots: String) -> void:
	await _loot(BOOTS)
	var rule: Script = preload("res://scripts/combat/weight_penalty523.gd")
	var catalog: RefCounted = world.original_skills.catalog
	var hercules: String = str(catalog.source523.record_for_spell(113902))
	var job: String = world.job_class
	check(not world.item_weight_index.has(LOAD) and not world.inventory.has(LOAD), "the load is the test's own")
	world.item_weight_index[LOAD] = 1
	if not await _open(_npc("잡화상인"), "heavy"): return
	for free: bool in [false, true]:
		world.job_class = "광전사" if free else job
		if free: catalog.learned[hercules] = 1
		world._invalidate_equipment_static()
		world.inventory.erase(LOAD)
		var limit: int = world._carrying_capacity() * int(world.carried_weight.scale)
		world.inventory[LOAD] = ceili((limit * 0.9 - world._inventory_weight_units()) / world.carried_weight.scale)
		world.mark_ownership_changed()
		world._update_hud()
		await frames(2)
		var share: float = world._inventory_weight_units() * 100.0 / limit
		check(share >= 90.0 and share < 90.1 and rule.attacks_freely(world) == free, "the bag weighs 90%%: %.4f, free=%s" % [share, free])
		var shown: String = "%.3f%%" % (floorf(share * 1000.0 + 0.000001) / 1000.0)
		if not store.sell_list.lines.is_empty():
			store.sell_list.remove(0)
			store._show_sell_list()
		store.order._redraw(store)
		world._update_hud() # a publish between the two carts changes nothing
		var buying: Array = _weight_texts(store.order.scene)
		await _tap_item(boots, _ids(boots)[0])
		var selling: Array = _weight_texts(store.sell_list.scene)
		metrics["weight line free=%s" % free] = [buying, selling]
		check(selling == buying and buying[0] == shown and buying[1] == ("무게 패널티 없음" if free else str(store.Order.Menu.WEIGHT_RULE.TEXT.original(store.Order.Menu.WEIGHT_RULE.UNABLE_LABEL))), "both carts say the same at 90%%, free=%s: %s %s" % [free, buying, selling])
	catalog.learned.erase(hercules)
	world.job_class = job
	world.inventory.erase(LOAD)
	world.item_weight_index.erase(LOAD)
	world._invalidate_equipment_static()
	world.mark_ownership_changed()
	world._update_hud()
	store.sell_list.clear()
	store._show_sell_list()

func _weight_texts(scene: Node2D) -> Array:
	var cart: Node2D = scene.project_player([66852]).player
	return [968, 616].map(func(offset: int) -> String: return str(cart.source_nodes[offset].get_meta("source_text").original_options.text))
