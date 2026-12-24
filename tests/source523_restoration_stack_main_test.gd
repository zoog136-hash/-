extends "res://tests/source523_npc_local_main_test.gd"
## An old shop potion balance (its plain name) beside the original item, on
## actual Main with the original 523 definitions and UI: loading moves bag,
## shelf and quickslot to the original key with nothing lost, also when no
## save can be written, and the original merchant sells onto that one stack.
const STACK_OWNER = preload("res://scripts/loot/current523_native_stack.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SHOP_TOUCH = preload("res://tests/shop_purchase523_test.gd")
const STORE = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const OLD_KEYS := {237:"고급 체력 회복제 (각인)",236:"강력 체력 회복제 (각인)"}
const OFFERS := {237:1931,236:37718}

func _expect(ok: bool, label: String) -> bool:
	check(ok,label)
	return ok

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"SOURCE523_RESTORATION_STACK_MAIN_RESULT","old potion stock at the original merchant"): return
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_size(root.size)
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	freeze(world)
	if _expect(QA.enter_game(world,"기사"), "enter original Main with a fresh character"):
		await frames()
		await _exercise(world)
	world.queue_free()
	await frames()
	print("SOURCE523_RESTORATION_STACK_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":[] if failures == 0 else [failures]}))
	quit(0 if failures == 0 else 1)

func _exercise(world: TwilightWorld) -> void:
	world.level = 80
	world.gold = 100000
	if not _expect(world._save_game(true) == OK, "a pre-purchase save is durable"): return
	world._load_game(true)
	await frames()
	var bag_key: String = str(world._catalog_item_from_source_id("m523:item:237").get("name",""))
	var depot_key: String = str(world._catalog_item_from_source_id("m523:item:236").get("name",""))
	if not _expect(not bag_key.is_empty() and not depot_key.is_empty(), "both original potions are registered on normal boot"): return
	world.inventory[OLD_KEYS[237]] = 3
	world.warehouse.stacks[OLD_KEYS[236]] = 4
	world.mark_ownership_changed()
	for id: int in OLD_KEYS:
		var legacy: Dictionary = world._find_catalog_item_record(OLD_KEYS[id])
		var original: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
		check(legacy.get("source_item_class_id") == id and legacy.get("source_bless_raw") == 1
			and STACK_OWNER.restoration_metadata(original).get("ok",false) and not world.item_life523.has_life_row(original)
			and world._eva_auto_potion_blocked(legacy,id) and world._eva_auto_potion_blocked(original,id),
			"both owners have the same normal original identity, healing and automatic-use gate #%d" % id)
		world.ui_preferences.item_locks[OLD_KEYS[id]] = true
	check(not world.source_shop.reconcile_material_stacks() and world.inventory.get(OLD_KEYS[237]) == 3
		and world.warehouse.stacks.get(OLD_KEYS[236]) == 4, "old locked stock keeps its original representation and full quantity")
	for id: int in OLD_KEYS: world.ui_preferences.item_locks.erase(OLD_KEYS[id])
	var quick_index: int = world.hud.quickslot_index(0)
	world._on_quickslot_assignment_requested(quick_index,"item", OLD_KEYS[237])
	if not _expect(world.quickslots[quick_index].get("id") == OLD_KEYS[237] and world._save_game(true) == OK,"save the exact old bag, shelf and quickslot keys"): return
	var old_disk: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	world._load_game(true)
	world.equipment_collections.test_save_writer = Callable()
	# legacy_item_migration523.gd moves them in memory; the file follows with
	# the next save that can be written.
	check(int(world.inventory.get(OLD_KEYS[237],0)) + int(world.inventory.get(bag_key,0)) == 3
		and int(world.warehouse.stacks.get(OLD_KEYS[236],0)) + int(world.warehouse.stacks.get(depot_key,0)) == 4
		and world.quickslots[quick_index].get("id") in [OLD_KEYS[237],bag_key] and FileAccess.get_sha256(world.save_path()) == old_disk,
		"a load whose save is refused loses nothing and leaves the file as it was")
	world._load_game(true)
	await frames()
	if not _expect(world.inventory.get(bag_key) == 3 and world.warehouse.stacks.get(depot_key) == 4
			and not world.inventory.has(OLD_KEYS[237]) and not world.warehouse.stacks.has(OLD_KEYS[236]),
			"reload moves only the two verified alias balances to their original IDs (%s)" % [str([
				world.inventory.get(bag_key,0),world.inventory.get(OLD_KEYS[237],0),
				world.warehouse.stacks.get(depot_key,0),world.warehouse.stacks.get(OLD_KEYS[236],0)])]): return
	check(world.quickslots[quick_index].get("id") == bag_key, "the retained quickslot follows the verified original ID")
	check(world._save_game(true) == OK, "the moved balances are saved")
	var on_disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(on_disk is Dictionary and on_disk.get("quickslots",[]).size() > quick_index
		and on_disk.quickslots[quick_index].get("id") == bag_key,
		"the owner quantities and quickslot are saved together")
	var window: RefCounted = await _open_original_merchant(world)
	if window == null: return
	var start_gold: int = world.gold
	var prices: int = 0
	world.inventory[bag_key] = int(SOURCE.row("ItemClass",237).MaxStackAmount)
	check(not world.source_shop.quote_merchant(OFFERS[237],1).get("ok",true), "the original potion stack cap still blocks another purchase")
	world.inventory[bag_key] = 3
	for id: int in OFFERS:
		var quote: Dictionary = world.source_shop.quote_merchant(OFFERS[id],2)
		var key: String = bag_key if id == 237 else depot_key
		if not _expect(quote.get("ok",false) and quote.get("name") == key, "the actual merchant quotes the original key for #%d" % id): return
		prices += int(quote.payment.amount)
		var row: int = window.goods().find_custom(func(entry: Dictionary) -> bool: return int(entry.id) == int(OFFERS[id]))
		if not _expect(row >= 0 and _owned_text(window,row) == ("3" if id == 237 else ""), "the original store shows the count of the selected bag item, and no number for one the bag has none of (#%d: '%s')" % [id,_owned_text(window,row)]): return
		if id == 237:
			var before_failure: String = FileAccess.get_sha256(world.save_path())
			world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
			var touched: bool = await _buy_two(window,row)
			world.equipment_collections.test_save_writer = Callable()
			if not touched: return
			check(not window.last_purchase.get("ok",true) and world.inventory.get(bag_key) == 3 and world.gold == start_gold
				and world.source_shop.orders().is_empty() and FileAccess.get_sha256(world.save_path()) == before_failure,
				"a failed purchase preserves the original stock, currency, pending orders and save")
			# World.failed_save_left_file_unchanged: only an uncertain write blocks.
			check(world.source_shop.quote_merchant(OFFERS[id],2).get("ok",false),
				"a refused write that left the file unchanged does not block the next purchase")
			window.close()
			world.hud._close_workspace()
			world._load_game(true)
			await frames()
			window = await _open_original_merchant(world)
			if window == null: return
			row = window.goods().find_custom(func(entry: Dictionary) -> bool: return int(entry.id) == int(OFFERS[id]))
			if not _expect(row >= 0 and _owned_text(window,row) == "3", "reload reopens the original store with the preserved balance"): return
		if not await _buy_two(window,row): return
		if not _expect(window.last_purchase.get("ok",false), "the original NPC screen issues the paid source item"): return
		check(_owned_text(window,row) == ("5" if id == 237 else "2"), "the original store count is refreshed after purchase")
	check(world.gold == start_gold - prices and world.inventory.get(bag_key) == 5 and world.inventory.get(depot_key) == 2,
		"normal UI buys and claims the exact combined stock, with the quoted debit")
	check(world.warehouse.stacks.get(depot_key) == 4 and _exact_quantities(world,bag_key,237) == [5] and _exact_quantities(world,depot_key,236) == [2],
		"old and new inventory quantities have one receipt stack per ID while the warehouse stays separate")
	window.close()
	world.hud._close_workspace()
	await frames()
	var control: Control = world.hud.original_quickslot_control(0)
	if not _expect(is_instance_valid(control), "original registered quickslot exists"): return
	var before: int = maxi(1,world._effective_max_hp() - 300)
	world.hp = before
	world.item_use_cooldowns.clear()
	tap(control)
	await frames()
	check(world.hp - before in range(47,58) and world.inventory.get(bag_key) == 4 and world.inventory.get(depot_key) == 2,
		"the original quickslot heals and consumes one unit of only the selected original potion")
	world._load_game(true)
	await frames()
	check(world.inventory.get(bag_key) == 4 and world.warehouse.stacks.get(depot_key) == 4 and world.quickslots[quick_index].get("id") == bag_key,
		"durable quantities and the original quickslot remain linked after reopening")

func _open_original_merchant(world: TwilightWorld) -> RefCounted:
	var row: Dictionary = SOURCE.row("MerchantGoods",OFFERS[237])
	var merchant: Dictionary = world.source_shop.npc_definitions.records.get(str(int(row.get("MerchantsID",0))),{})
	var npc_id: int = 0
	for link: Dictionary in merchant.get("object_links",[]):
		var candidate: int = int(link.get("earth_object_id",0))
		if "shop" in TOWN.actions_for_class(candidate):
			npc_id = candidate
			break
	if not _expect(npc_id > 0, "the NPC stock is linked to an original town actor"): return null
	var ref: String = "m523npc:%d" % npc_id
	var at: Vector2 = world.player.global_position + Vector2(40,0)
	var source_npc: Dictionary = SOURCE.row("EarthObjectClass",npc_id)
	var desc: Dictionary = SOURCE.row("DescData_Korean",int(source_npc.get("DescID",0)))
	var field := PlayableField.new()
	field.data = {"npc_spawn":[{"id":ref,"name":TOWN.display_name(str(desc.get("Description",""))).name,
		"source523_earth_object_class_id":npc_id,"source523_actions":TOWN.actions_for_class(npc_id),"position":[at.x,at.y]}]}
	world.field_map = field
	world.hud.open_npc_shop(ref)
	await frames()
	var window: RefCounted = world.hud.original_main_ui_controller.store_window()
	return window if _expect(window != null and window.is_open(), "original NPC Store_All opens") else null

## The owned count a player sees on a goods row. The store hides it at zero
## (#2309, source_main_store_window._owned_label): the scene's own sample digits
## stay in the hidden label, so what is drawn is what counts.
func _owned_text(window: RefCounted, index: int) -> String:
	var row: Node = window._list.content.get_child(index)
	for node: Node in row.source_nodes.values():
		if node.name == &"Text_Amount" and node.has_meta("source_text"):
			return str(node.get_meta("source_text").original_options.text) if node.visible else ""
	return "no count label"

func _buy_two(window: RefCounted, index: int) -> bool:
	var list: RefCounted = window._list
	var content: Node2D = list.content
	content.position.y = clampf(list.top - (STORE.ROW_HEIGHT + STORE.ROW_GAP)*float(index),list.bottom,list.top)
	await process_frame
	var slot: Node = SHOP_TOUCH._slot_root(content.get_child(index))
	var button: Variant = SHOP_TOUCH.routable_button(slot) if slot != null else null
	var point: Vector2 = SHOP_TOUCH.button_point(button)
	if not _expect(point.is_finite() and root.get_visible_rect().has_point(point),"the original product row is on screen"): return false
	var hud: Node = window._hud.get_ref()
	var hit: Dictionary = SHOP_TOUCH.hit_report(hud.original_main_ui_controller,point,button)
	await _tap_point(point)
	if not window.calculator.is_open():
		var direct: Dictionary = window._buy_requested(index)
		window.calculator.close()
		check(false,"the product row touch did not open its keypad: %s" % JSON.stringify({"hit":hit,"direct":direct,"index":index,"keyboard_blocked":hud.blocks_keyboard_input()}))
		return false
	check(true,"touching the original product row opens the quantity keypad")
	await _tap_point(SHOP_TOUCH.keypad_point(window.calculator,"Nd_Keypad/Btn_No_2"))
	if not _expect(window.calculator.value == 2,"touching the original keypad selects two items"): return false
	await _tap_point(SHOP_TOUCH.keypad_point(window.calculator,"Btn_Select"))
	await SHOP_TOUCH.confirm_cart(self,window)
	await frames()
	return _expect(not window.calculator.is_open(),"the original confirm button submits the purchase")

func _tap_point(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 96
		event.position = point
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame

func _exact_quantities(world: TwilightWorld, key: String, item_id: int) -> Array:
	var amounts: Array = []
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") != key: continue
		var owned: Dictionary = STACK_OWNER.proof(world,uid)
		if owned.get("receipt",{}).get("item_class_id") == item_id: amounts.append(int(owned.remaining))
	return amounts
