extends "res://tests/clan_merchant_purchase_main_test.gd"
## 최상급 변신 뽑기권(혈맹상점) (user report 2026-11-30, 혈맹 상인 rows that gave
## nothing usable): its original market (MarketPurchase 56873) names server
## set 274, which the original ServerLimit table lists no world for, so the
## owned ticket answered "해당 아이템을 사용할 수 없습니다". With the real pack,
## on the actual Main: both 혈맹 상인 tickets are bought with the Store_All
## row tap -> keypad 1 -> 확 인 and used with two touches on the bag slot;
## each draws one original card (the original card result window is closed
## with its own close tap). Without the pack (CI) the rule is checked.
const TICKET_ROWS: Dictionary = {18983:"변신", 18993:"마법인형"}
var evidence: Dictionary = {}

func run() -> void:
	snapshot_user("user://")
	check(TICKET_ROWS.size() == 2,"two 혈맹 상인 draw tickets")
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
		if pack_mode: await _ticket_route()
	print("CLAN_MERCHANT_TICKET_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "혈맹 상인 draw tickets bought and used on actual Main")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _ticket_route() -> void:
	var runtime = world.source_shop
	check(runtime.catalog._related("ServerLimit",274).is_empty(),"the original ServerLimit table lists no world for set 274")
	var spawns: Array = _clan_merchant_spawns()
	if not check(not spawns.is_empty(),"a 혈맹 상인 is placed in town"): return
	world.level = maxi(int(world.level), 80)
	world._update_hud()
	var window: Object = await _open_by_touch(spawns[0])
	if not check(window != null,"a touch on the 혈맹 상인 opens the original store"): return
	var goods: Array = window.goods().duplicate(true)
	var bought: Dictionary = {}
	for index: int in goods.size():
		var row_id: int = int(goods[index].id)
		if not TICKET_ROWS.has(row_id): continue
		_fund(runtime,row_id)
		var quote: Dictionary = runtime.quote_merchant(row_id,1)
		if not check(quote.get("ok",false),"row %d is on sale: %s" % [row_id,str(quote.get("reason",""))]): continue
		var name: String = str(quote.name)
		var before: int = int(world.inventory.get(name,0))
		if not window.is_open(): window = await _open_by_touch(spawns[0])
		var result: Dictionary = await _buy_row(window,index)
		check(result.get("ok",false) and int(world.inventory.get(name,0)) == before + 1,"row %d %s: bought into the bag (%s)" % [row_id,name,str(result.get("reason",""))])
		bought[row_id] = name
	if window != null and window.is_open(): window.close()
	await frames(2)
	for row_id: int in TICKET_ROWS:
		if not bought.has(row_id): continue
		var name: String = bought[row_id]
		var have: int = int(world.inventory.get(name,0))
		var cards_before: String = JSON.stringify(world.card_draw_fusion.export_state())
		if not await open_bag(): check(false,"the bag opens"); continue
		world.hud.refresh_inventory(world.inventory); await frames(2)
		var ref: String = bag_reference(name)
		var at: Vector2 = await bag_point(ref) if not ref.is_empty() else Vector2.INF
		if not check(at.is_finite(),"%s is on a bag slot" % name): continue
		world.hud.message_label.text = ""
		await tap(at); await frames(2); await tap(at); await frames(10)
		var said: String = str(world.hud.message_label.text)
		var ctl: Variant = world.hud.original_main_ui_controller
		var result_window: Variant = ctl.feature_window("card_gacha_result") if ctl.has_method("feature_window") else null
		check(int(world.inventory.get(name,0)) == have - 1,"%s: two bag touches use one ticket (%s)" % [name,said])
		check(JSON.stringify(world.card_draw_fusion.export_state()) != cards_before,"%s: one original %s card is drawn" % [name,TICKET_ROWS[row_id]])
		check(result_window != null and result_window.is_open(),"%s: the original card result window shows it" % name)
		evidence[name] = said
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
