extends "res://tests/skill_card_deck_main_test.gd"
## Use the original shop, bag and 523 definitions in one isolated Main.
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SHOP_QA = preload("res://tests/shop_purchase523_test.gd")
const DRAW_PACKS := [[134633,65172,"변신"],[200688,65182,"마법인형"],[254078,86278,"성물"]]

func issue(id: int) -> Dictionary:
	var record: Dictionary = CASH.native_record(w,id)
	var granted: Dictionary = SUPPLY.stage(w,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"isolated_fixture"})
	if not check(not record.is_empty() and granted.get("ok",false),"issue exact original item #%d: %s" % [id,granted.get("error","")]): return {}
	w.inventory = granted.overrides.inventory
	w.item_instances = granted.overrides.item_instances
	w._update_hud()
	return record

func displayed_quantities(record: Dictionary) -> Array[int]:
	var quantities: Array[int] = []
	if not await open_bag():
		check(false,"open the original bag")
		return quantities
	var old: String = CASH.label(int(record.source_item_class_id))
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for row: Dictionary in view._slots.entries().get("current_display_rows",[]):
		if str(row.get("reference","")).get_slice("@@@",0) in [record.name,old]: quantities.append(int(row.amount))
	quantities.sort()
	return quantities

func confirm_purchase(offer_id: int) -> void:
	hud.open_shop()
	await frames(4)
	var shop: RefCounted = hud.original_main_ui_controller.get("_shop_window")
	if not check(shop != null and shop.is_open(),"the original Shop_All window opens"): return
	for index: int in shop.tabs.size():
		if offer_id in shop.tabs[index].products:
			shop.select_tab(index)
			break
	var products: Array = shop.call("_products")
	if not check(products.any(func(product: Dictionary) -> bool: return int(product.id) == offer_id),"offer #%d is in its original tab" % offer_id): return
	# Request the selected product through the original offer callback. The
	# keypad confirmation below uses a real screen touch.
	var selected: Dictionary = shop.call("_buy",offer_id)
	if not check(selected.get("requested") == offer_id and shop.calculator.is_open(),"the original quantity keypad opens for the offer: " + str(selected)): return
	await tap(SHOP_QA.keypad_point(shop.calculator,"Btn_Select"))
	await frames()
	var bought: Dictionary = shop.last_purchase
	shop.close()
	hud.call("_close_workspace")
	await frames()
	check(bought.get("ok",false) and bought.get("delivered",false),"the shop keypad buys the actual pack: " + str(bought.get("reason","")))

func order_and_claim(offer: int, record: Dictionary, reject_save: bool) -> void:
	var shop: RefCounted = w.source_shop
	var bought: Dictionary = shop.buy(offer,1)
	if not check(bought.get("ok",false) and not bought.get("delivered",false),"the existing purchase flow creates a pending order"): return
	var id: String = str(bought.order_id)
	var pending: Dictionary = shop.state.orders[id]
	var cash_key: String = str(shop._bindings.get("4:%d" % int(record.source_item_class_id),{}).get("name",""))
	var cash_before: int = int(w.inventory.get(cash_key,0))
	var native_before: int = int(w.inventory.get(record.name,0))
	var legacy: Dictionary = shop._grant(pending.goods,w.inventory.duplicate(true),int(w.gold),w.item_instances.duplicate(true),int(w.next_item_instance_id))
	var legacy_bag: Dictionary = legacy.get("inventory",{})
	if reject_save:
		check(legacy.get("ok",false) and int(legacy_bag.get(record.name,0)) == native_before
			and int(legacy_bag.get(cash_key,0)) == cash_before + 1,"the old doll pack grant creates separate cash and native balances")
	else:
		check(legacy.get("ok",false) and int(legacy_bag.get(record.name,0)) == native_before + 1
			and int(legacy_bag.get(cash_key,0)) == cash_before,"the period-alias stock route already treats this relic purchase as native")
	if reject_save:
		var hash_before: String = FileAccess.get_sha256(w.save_path())
		var temp: String = w.save_path() + ".tmp"
		if not check(DirAccess.make_dir_absolute(temp) == OK,"block the actual atomic writer in the isolated profile"): return
		var refused: Dictionary = shop.claim(id)
		DirAccess.remove_absolute(temp)
		check(not refused.get("ok",false) and shop.state.orders[id].status == "pending"
			and int(w.inventory.get(record.name,0)) == 1 and FileAccess.get_sha256(w.save_path()) == hash_before,
			"failed claim preserves the order, quantity and saved bytes")
		w._load_game(true)
		await frames()
	check(shop.claim(id).get("ok",false) and not shop.claim(id).get("ok",false),"the pending order grants once on retry")
	w._update_hud()
	await frames()

func owned_cards(category: String) -> int:
	var total: int = w.card_draw_fusion.owned[category].size()
	for amount: Variant in w.card_draw_fusion.spare[category].values(): total += int(amount)
	return total

func use_draw_packs() -> void:
	for sample: Array in DRAW_PACKS:
		var id: int = int(sample[0])
		var category: String = str(sample[2])
		var record: Dictionary = issue(id)
		if not check(not record.is_empty() and CASH.shared_draw_pack(w,id).get("sourceId") == record.get("sourceId"),"both routes agree on original draw #%d" % id): continue
		var shop: RefCounted = w.source_shop
		var offer: int = int(sample[1])
		var quote: Dictionary = shop.quote(offer)
		if not check(quote.get("ok",false),"the original offer is available: " + str(quote.get("reason",""))): continue
		var wallet: String = str(quote.payment_binding.name)
		var balance: int = int(w.inventory[wallet])
		if category == "변신":
			await confirm_purchase(offer)
		else:
			await order_and_claim(offer,record,category == "마법인형")
		check(int(w.inventory.get(wallet,0)) == balance - int(quote.payment.amount),"the exact original offer price is debited once")
		var quantities: Array[int] = await displayed_quantities(record)
		check(quantities == [2],"the original bag has a single two-unit stack for #%d (%s)" % [id,str(quantities)])
		var draws: int = 0
		for grant: Dictionary in CASH.definition(id).draws: draws += int(grant.count)
		var before: int = owned_cards(category)
		for remaining: int in [1,0]:
			var used: Dictionary = await use_from_bag(record.name)
			check(used.get("used") == 1 and int(w.inventory.get(record.name,0)) == remaining,"one original bag activation consumes one pack in %s: %s" % [category,str(used)])
			await close_popups()
		check(owned_cards(category) == before + (2 * draws),"both original packs grant their complete %s draws" % category)
		w._load_game(true)
		await frames()
		check(not w.inventory.has(record.name) and owned_cards(category) == before + (2 * draws),"the debits and card results survive reload")
		evidence[str(id)] = {"bag":quantities,"cards_per_pack":draws}

func nested_box() -> void:
	var record: Dictionary = issue(273931)
	if not check(not record.is_empty() and CASH.shared_inventory_package(w,273931).get("sourceId") == record.get("sourceId"),"the two class-specific box rules give exactly the same pack"): return
	var parent: Dictionary = CASH.box_record(w,273921)
	w.inventory[parent.name] = 1
	w._update_hud()
	check((await use_from_bag(parent.name)).get("used") == 1,"the actual mixed parent opens in the bag")
	check(await displayed_quantities(record) == [3],"two boxes from the parent join the one originally owned")
	var pack: Dictionary = CASH.shared_draw_pack(w,KNIGHT_PACK)
	var before: int = int(w.inventory.get(pack.name,0))
	check((await use_from_bag(record.name)).get("used") == 1 and int(w.inventory.get(pack.name,0)) == before + 1,
		"a merged box uses once and gives the exact knight pack")

func restore_old_draw() -> void:
	var record: Dictionary = issue(134633)
	if record.is_empty(): return
	var old: Dictionary = CASH.box_record(w,134633)
	w.inventory[old.name] = 1
	w._update_hud()
	check(await displayed_quantities(record) == [1,1] and w._save_game(true) == OK,"save the two original rows in the historical format")
	w._load_game(true)
	await frames()
	check(await displayed_quantities(record) == [2],"normal save loading consolidates historical stock into one row")
	w.inventory[old.name] = 1
	w._set_item_locked(old.name,true)
	check(w._save_game(true) == OK,"persist one locked legacy one separately")
	w._load_game(true)
	await frames()
	check(await displayed_quantities(record) == [1,2] and w._item_locked(old.name),"the locked one stays separate after reload")

func restore_material_box() -> void:
	var record: Dictionary = issue(203702)
	if not check(not record.is_empty() and CASH.shared_inventory_package(w,203702).get("sourceId") == record.get("sourceId"),"both owners agree on the guaranteed powder box"): return
	check(CASH.shared_inventory_package(w,203682).is_empty(),"its weighted parent keeps its original separate path")
	var old: Dictionary = CASH.box_record(w,203702)
	w.inventory[old.name] = 1
	w._update_hud()
	check(await displayed_quantities(record) == [1,1] and w._save_game(true) == OK,"save split old powder boxes")
	w._load_game(true)
	await frames()
	check(await displayed_quantities(record) == [2],"old powder boxes reload as one stack")
	var powder: Dictionary = CASH.native_record(w,117544)
	var before: int = int(w.inventory.get(powder.name,0))
	check((await use_from_bag(record.name)).get("used") == 1 and int(w.inventory.get(powder.name,0)) == before + 400,
		"using one powder box yields its exact 400 original materials")
	w._load_game(true)
	await frames()
	check(int(w.inventory.get(record.name,0)) == 1 and int(w.inventory.get(powder.name,0)) == before + 400,
		"the box debit and exact powder amount survive reload")

func run() -> void:
	if SOURCE.not_installed() or OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		print("SOURCE523_SHARED_PACKAGES_SKIP private original inputs unavailable")
		quit()
		return
	root.size = Vector2i(1280,720)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	hud = w.hud
	w.set_process(false)
	w.field_population.set_process(false)
	w.save_timer = -100000
	if check(QA.enter_game(w,"기사"),"enter actual Main with the isolated character"):
		w.player.set_physics_process(false)
		await frames(6)
		w.inventory["명예 코인"] = 400000
		w._update_hud()
		check(CASH.shared_draw_pack(w,180493).is_empty() and CASH.shared_draw_pack(w,373901).is_empty(),"dated packs retain the separate path")
		check(CASH.shared_draw_pack(w,293382).get("sourceId") == "m523:item:293382","distinct table rows with the same 2016–2099 dates are equivalent")
		await use_draw_packs()
		await nested_box()
		await restore_material_box()
		await restore_old_draw()
	w.queue_free()
	await frames()
	print("SOURCE523_SHARED_PACKAGES_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)
