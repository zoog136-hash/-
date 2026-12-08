extends "res://tests/clan_merchant_purchase_main_test.gd"
## 혈맹 상인 goods that had no inventory owner (user report 2026-11-30: rows of
## 기란 혈맹 상인 린 were bought but gave nothing usable). With the real 523
## pack and the original UI pack, on the actual Main without a clan:
## - the original 523 boxes (상급 변신·마법인형 카드 상자, 힘·민첩·지식의 룬
##   (각인) 상자) are bought with the original Store_All row tap -> keypad 1 ->
##   확 인, land in the bag, and two touches on the bag slot open them with
##   their original LuckyBagEntityView contents (a rune / a card);
## - 변신·마법인형 제작 코인 rows pay into the coin wallets the crafts spend;
## - 트루타겟 석판 상자 (siege-zone contents) stays unsold.
## Without the pack (CI) the rule pieces are checked. user:// is restored.
const GOODS_RUNTIME := preload("res://scripts/shop/source523_shop_runtime.gd")
const GOODS_INV := preload("res://scripts/loot/patch523_item_inventory.gd")
## MerchantGoods ID -> what the bag receives.
const BOX_ROWS: Dictionary = {12861:"힘의 룬", 12871:"민첩의 룬", 12881:"지식의 룬", 12621:"변신", 12631:"마법인형"}
const COIN_ROWS: Dictionary = {12641:"변신 제작 코인", 12651:"마법인형 제작 코인"}
const SIEGE_BOX_ROW: int = 10932
var evidence: Dictionary = {}

func run() -> void:
	snapshot_user("user://")
	_goods_rules()
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		var runtime: Variant = world.get("source_shop")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and runtime != null and runtime.npc_definitions.problem.is_empty() and not runtime.npc_definitions.loaded_sha256.is_empty()
		evidence["pack_mode"] = pack_mode
		if pack_mode: await _goods_route()
	print("CLAN_MERCHANT_GOODS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "혈맹 상인 goods route")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _goods_rules() -> void:
	check(GOODS_RUNTIME.clan_conditions_waived("린 · 기란 혈맹 상인"),"the 혈맹 상인 is known by its original label")
	check(GOODS_INV.COIN_WALLETS.get(3242) == "변신 제작 코인" and GOODS_INV.COIN_WALLETS.get(3252) == "마법인형 제작 코인","the coin rows name the existing wallets")
	check(not GOODS_RUNTIME.CLAN_GOODS_COIN.is_empty(),"a coin row binding is marked as a wallet payout only")

func _goods_route() -> void:
	var spawns: Array = _clan_merchant_spawns()
	if not check(not spawns.is_empty(),"a 혈맹 상인 is placed in town"): return
	var runtime = world.source_shop
	world.level = maxi(int(world.level), 80)
	world._update_hud()
	var window: Object = await _open_by_touch(spawns[0])
	if not check(window != null,"a touch on the 혈맹 상인 opens the original store"): return
	var goods: Array = window.goods().duplicate(true)
	var index_of: Dictionary = {}
	for index: int in goods.size(): index_of[int(goods[index].id)] = index
	var bought_names: Dictionary = {}
	for row_id: int in BOX_ROWS.keys() + COIN_ROWS.keys():
		if not check(index_of.has(row_id),"row %d is listed" % row_id): continue
		_fund(runtime, row_id)
		var quote: Dictionary = runtime.quote_merchant(row_id,1)
		if not check(quote.get("ok",false),"row %d is on sale: %s" % [row_id,str(quote.get("reason",""))]): continue
		var name: String = str(quote.name)
		var before: int = int(world.inventory.get(name,0))
		if not window.is_open(): window = await _open_by_touch(spawns[0])
		var bought: Dictionary = await _buy_row(window, int(index_of[row_id]))
		check(bought.get("ok",false),"row %d %s: row tap -> keypad 1 -> 확 인 buys it (%s)" % [row_id,name,str(bought.get("reason",""))])
		check(int(world.inventory.get(name,0)) == before + 1,"row %d: %s +1 in the bag" % [row_id,name])
		bought_names[row_id] = name
		if COIN_ROWS.has(row_id): check(name == COIN_ROWS[row_id] and GOODS_INV.coin_wallet(int(runtime.catalog.merchant_offer(row_id).goods.ItemClassID)) == name,"row %d pays into the %s wallet" % [row_id,name])
	_fund(runtime, SIEGE_BOX_ROW)
	var siege: Dictionary = runtime.quote_merchant(SIEGE_BOX_ROW,1)
	check(not siege.get("ok",false),"트루타겟 석판 상자 (siege-zone contents) stays unsold: %s" % str(siege.get("reason","")))
	if window != null and window.is_open(): window.close()
	await frames(2)
	evidence["bought"] = bought_names
	# Two touches on each box's bag slot open it with its original contents.
	for row_id: int in BOX_ROWS:
		if not bought_names.has(row_id): continue
		var name: String = bought_names[row_id]
		var bag_before: Dictionary = world.inventory.duplicate()
		var cards_before: String = JSON.stringify(world.card_draw_fusion.export_state())
		if not await open_bag(): check(false,"the bag opens"); continue
		world.hud.refresh_inventory(world.inventory); await frames(2)
		var ref: String = bag_reference(name)
		var at: Vector2 = await bag_point(ref) if not ref.is_empty() else Vector2.INF
		if not check(at.is_finite(),"%s is on a bag slot" % name): continue
		await tap(at); await frames(2); await tap(at); await frames(8)
		var message: String = str(world.hud.message_label.text)
		check(int(world.inventory.get(name,0)) == int(bag_before.get(name,0)) - 1,"%s: two bag touches open one box (%s)" % [name,message])
		var expected: String = BOX_ROWS[row_id]
		if expected.ends_with("의 룬"):
			var got: Array = []
			for key: Variant in world.inventory:
				if str(key).contains(expected) and int(world.inventory[key]) > int(bag_before.get(key,0)): got.append(str(key))
			check(not got.is_empty(),"%s gives its original %s (각인): %s" % [name,expected,str(got)])
			evidence[name] = got
		else:
			check(JSON.stringify(world.card_draw_fusion.export_state()) != cards_before,"%s gives an original %s card" % [name,expected])
			evidence[name] = message
		await _dismiss_reveal()
		check(not world.hud.is_card_reveal_busy(),"%s: the result window closes" % name)
		if world.hud.original_inventory_is_open(): world.hud.toggle_inventory()
		await frames(2)

## Closes the original card result window the way the player does: taps on
## its full-screen area (opens the closed cards, then the next page, then
## closes).
func _dismiss_reveal() -> void:
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	var window: Variant = ctl.feature_window("card_gacha_result") if is_instance_valid(ctl) and ctl.has_method("feature_window") else null
	for attempt: int in 60:
		if window == null or not window.is_open(): break
		var point: Vector2 = Vector2.INF
		var located: Dictionary = window._locate(window._scene,window._out,"Btn_Close")
		if located.get("ok",false):
			var node: Variant = located.player.source_nodes.get(located.offset)
			var button: Variant = node.get_meta("source_button") if node is Node and node.has_meta("source_button") else null
			point = button_point(button) if button != null else Vector2.INF
		if point.is_finite(): await tap(point)
		else: window._next()
		await create_timer(0.3).timeout
	await frames(2)
