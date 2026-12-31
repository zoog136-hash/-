extends SceneTree
## NPC 상점 / 유료 상점 purchase (user report 2026-11-17: "상점 npc 구매가 안돼",
## "유료상점 구매 안돼 드래그도 안돼 ui도 없어").
## Always (synthetic, no original files):
##  - a list row button hands its finger's drag to its list (source_button_router
##    `source_drag_forward`): a short tap still activates, a drag scrolls and does
##    not activate (the phone's touch went only to the row button before);
##  - the original quantity keypad (Common_Calculator) count rules and its
##    fail-closed member check;
##  - purchases pay and deliver in one save (NPC: bag or refused; 유료: bag, or
##    the 보관함 when the bag cannot take it) — source contract.
## With the real 523 pack (--source523-pack, original UI pack): actual Main in
## Giran town (Locations473) -> a touch on the merchant -> the
## original Store_All window -> row drag scrolls -> row tap opens the original
## keypad -> keypad taps (actual touch input) -> 확 인 -> adena paid, goods in
## the bag; the HUD 상점 -> original Shop_All with the original category tabs
## (MarketDisplayCategoryType) -> card drag scrolls -> tab tap switches the
## list -> card tap -> keypad -> game diamonds paid, goods in the bag.
## User report 2026-11-20 ("유료상점 구매안돼"): a refusal (다이아 0) was drawn
## under the full-screen window — the system message now sits above every
## original window, in the client's own words (DescData 268491); the original
## draw offers (MarketProduct UnitID 35, GotChaClass pools: 상급 변신/성물/
## 마법인형 뽑기) are bought and drawn from the original pools and weights; the
## tab bar / card list end at the shown screen, so every tab is reachable.
const ROUTER = preload("res://scripts/ui/original_ui/source_button_router.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const BUTTON = preload("res://scripts/ui/original_ui/source_button.gd")
const CALCULATOR = preload("res://scripts/ui/original_ui/source_main_calculator.gd")
const SHOP_WINDOW = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const STORE_WINDOW = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const SLOT_BAG = preload("res://scripts/ui/lineage_inventory_ui.gd")
const SLOT_WRITER = preload("res://scripts/skills/save_writer.gd")
const GIRAN := Vector2i(33441, 32813)
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class FakePack extends RefCounted:
	var manifest: Dictionary = {"scenes": {}}

## Only the offer and bag capacity are fixtures. The transaction, physical
## grants, inventory-row projection and disk writer are the real owners.
class SlotBag extends SLOT_BAG:
	var capacity: int = 1
	func _slot_capacity() -> int: return capacity

class SlotHud extends Node:
	var lineage_inventory_ui: Control = SlotBag.new()

class SlotCatalog extends RefCounted:
	var loaded_sha256: String = "a".repeat(64)
	var model_input_identity: Dictionary = {}
	func available() -> bool: return true
	func record(_table: String, id: int) -> Dictionary:
		return {"ID":id,"TestItem":false,"Name":"slot fixture","DescID":1}

class SlotHost extends Node:
	var inventory: Dictionary = {"occupied":1}
	var gold: int = 1000
	var item_instances: Dictionary = {}
	var next_item_instance_id: int = 1
	var pending_map_save_record: Dictionary = {}
	var patch523_owner_state_problem: String = ""
	var item_weight_index: Dictionary = {"occupied":0,"stack":0,"gear":0}
	var ui_preferences: Dictionary = {"item_locks":{}}
	var hud: SlotHud = SlotHud.new()
	var source_shop: RefCounted
	var writes: int = 0
	var path: String = "user://shop-slot-boundary-%d.json" % OS.get_process_id()
	func _enhancement_kind_for_record(record: Dictionary) -> String:
		return "weapon" if record.get("slot")=="weapon" else ""
	func _carrying_capacity() -> int: return 1000
	func _save_game(_quiet: bool, overrides: Dictionary = {}) -> Error:
		var result: Error = SLOT_WRITER.write(path,overrides)
		if result==OK: writes+=1
		return result

class SlotRuntime extends RUNTIME:
	var goods: Array = [{"unit_id":4,"class_id":549,"amount":2}]
	var payment: Dictionary = {"unit_id":4,"class_id":26,"amount":10}
	var payment_binding: Dictionary = {"gold":true,"name":"아데나"}
	func _quote(id: int, quantity: int, internal: bool) -> Dictionary:
		var ready: Dictionary = _ready_for_action(internal)
		if not ready.ok: return ready
		return {"ok":true,"offer_id":id,"quantity":quantity,"name":"slot fixture",
			"payment":payment.duplicate(),"payment_binding":payment_binding.duplicate(),"goods":goods.duplicate(true)}

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		printerr("SHOP_PURCHASE523_FAIL: ", label)
	return value

func _initialize() -> void: call_deferred("run")

func run() -> void:
	await router_forwarding()
	calculator_rules()
	cart_rules()
	market_slot_transactions()
	market_overfull_transactions()
	sources()
	await real_main()
	print("SHOP_PURCHASE523_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("real_main","")).ends_with("skipped"), "town merchant Store_All purchase with real touches on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Synthetic -------------------------------------------------------------

func slot_host() -> SlotHost:
	var host := SlotHost.new()
	var runtime := SlotRuntime.new()
	host.source_shop = runtime
	runtime.world = host
	runtime.catalog = SlotCatalog.new()
	runtime._bindings = {
		"4:26":{"gold":true,"name":"아데나"},
		"4:549":{"name":"stack","record":{"name":"stack","slot":"consumable"}},
		"4:8941":{"name":"gear","record":{"name":"gear","slot":"weapon"}},
		"34:1":{"name":"마일리지","record":{"name":"마일리지","slot":"currency"}}
	}
	return host

func free_slot_host(host: SlotHost) -> void:
	DirAccess.remove_absolute(host.path)
	host.hud.lineage_inventory_ui.free()
	host.hud.free()
	host.free()

func market_slot_transactions() -> void:
	var host := slot_host()
	var runtime: RefCounted = host.source_shop
	var bag: Control = host.hud.lineage_inventory_ui
	check(bag.purchase_fits_slots(host.inventory,host.item_instances,{}) and bag._project_entries(host.inventory,host.item_instances,{},{},{}).size()==bag.capacity,"market fixture starts exactly full")
	var before: Dictionary = host.inventory.duplicate(true)
	var bought: Dictionary = runtime.buy(1001,1,RUNTIME.Delivery.BAG_OR_BOX)
	check(bought.ok and not bought.get("delivered",true) and runtime.orders().size()==1,"full market bag keeps a paid pending order")
	check(host.gold==990 and host.inventory==before and host.item_instances.is_empty() and host.writes==1,"deferred purchase charges once and grants nothing")
	var pending: String = str(bought.get("order_id",""))
	var snapshot: String = FileAccess.get_sha256(host.path)
	var received: Dictionary = runtime.claim(pending)
	check(not received.ok and str(received.get("reason","")).contains("가방 공간") and runtime.orders().size()==1,"full bag refuses inbox claim without consuming the order")
	check(host.inventory==before and host.gold==990 and host.writes==1 and FileAccess.get_sha256(host.path)==snapshot,"refused inbox claim preserves balances and disk")
	host.inventory.erase("occupied")
	received = runtime.claim(pending)
	check(received.ok and host.inventory.get("stack",0)==2 and host.gold==990 and host.writes==2,"one freed slot receives the paid stack once")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.path))
	runtime.accept_load(saved)
	check(not runtime.claim(pending).ok and runtime.orders().is_empty() and host.inventory.get("stack",0)==2 and host.writes==2,"reload cannot replay a claimed order")
	free_slot_host(host)
	# A full bag can still add to the same stack; wallets never add rows.
	host = slot_host(); runtime = host.source_shop; bag = host.hud.lineage_inventory_ui
	host.inventory = {"stack":5}
	bought = runtime.buy(1001,1,RUNTIME.Delivery.BAG_OR_BOX)
	check(bought.ok and bought.get("delivered",false) and host.inventory.stack==7 and runtime.orders().is_empty(),"existing stack receives immediately at slot capacity")
	bought = runtime.buy(1001,1,RUNTIME.Delivery.BOX)
	received = runtime.claim(str(bought.get("order_id","")))
	check(received.ok and host.inventory.stack==9 and host.gold==980 and bag.purchase_fits_slots(host.inventory,host.item_instances,{}),"existing stack inbox claim needs no extra slot or payment")
	free_slot_host(host)
	# Two physical units need two rows even when they share an item name.
	host = slot_host(); runtime = host.source_shop; bag = host.hud.lineage_inventory_ui
	bag.capacity = 2
	host.inventory = {"gear":1}
	host.item_instances = {"7":{"name":"gear","level":6,"record":{"name":"gear","slot":"weapon"}}}
	host.next_item_instance_id = 8
	runtime.goods = [{"unit_id":4,"class_id":8941,"amount":2}]
	before = host.item_instances.duplicate(true)
	bought = runtime.buy(1002,1,RUNTIME.Delivery.BAG_OR_BOX)
	pending = str(bought.get("order_id",""))
	check(bought.ok and not bought.get("delivered",true) and runtime.orders().size()==1,"two physical items cannot fit one free slot")
	check(host.item_instances==before and host.next_item_instance_id==8 and host.inventory.gear==1,"rejected physical grant cannot leak provisional IDs")
	snapshot = FileAccess.get_sha256(host.path)
	check(not runtime.claim(pending).ok and FileAccess.get_sha256(host.path)==snapshot and host.item_instances==before,"physical inbox claim preserves pending goods at one free slot")
	bag.capacity = 3
	received = runtime.claim(pending)
	check(received.ok and host.inventory.gear==3 and host.item_instances.size()==3 and host.next_item_instance_id==10 and host.gold==990,"physical claim succeeds once at the exact slot boundary")
	check(host.item_instances["7"].level==6 and bag.purchase_fits_slots(host.inventory,host.item_instances,{}) and not runtime.claim(pending).ok,"existing enhancement survives and physical order cannot replay")
	free_slot_host(host)

func market_overfull_transactions() -> void:
	# Pickups may already exceed the slot readout. Existing stacks and wallets
	# must retain their prior purchase/claim behavior without adding a row.
	for sample: Dictionary in [
		{"label":"stack","goods":[{"unit_id":4,"class_id":549,"amount":2}],"bag":{"occupied":1,"stack":7},"twice":{"occupied":1,"stack":9},"gold":990,"twice_gold":980},
		{"label":"adena","goods":[{"unit_id":4,"class_id":26,"amount":20}],"bag":{"occupied":1,"stack":5},"twice":{"occupied":1,"stack":5},"gold":1010,"twice_gold":1020},
		{"label":"wallet","goods":[{"unit_id":34,"class_id":1,"amount":3}],"bag":{"occupied":1,"stack":5,"마일리지":3},"twice":{"occupied":1,"stack":5,"마일리지":6},"gold":990,"twice_gold":980}]:
		var host := slot_host()
		var runtime: RefCounted = host.source_shop
		var bag: Control = host.hud.lineage_inventory_ui
		host.inventory = {"occupied":1,"stack":5}
		runtime.goods = sample.goods
		var before: int = bag._project_entries(host.inventory,host.item_instances,{},{},{}).size()
		check(before>bag.capacity,"overfull fixture "+str(sample.label))
		var bought: Dictionary = runtime.buy(1001,1,RUNTIME.Delivery.BAG_OR_BOX)
		check(bought.ok and bought.get("delivered",false) and runtime.orders().is_empty() and host.inventory==sample.bag and host.gold==sample.gold,"overfull bag accepts row-neutral purchase: "+str(sample.label))
		bought = runtime.buy(1001,1,RUNTIME.Delivery.BOX)
		var received: Dictionary = runtime.claim(str(bought.get("order_id","")))
		check(received.ok and runtime.orders().is_empty() and host.inventory==sample.twice and host.gold==sample.twice_gold and bag._project_entries(host.inventory,host.item_instances,{},{},{}).size()==before,"overfull bag accepts row-neutral inbox claim: "+str(sample.label))
		free_slot_host(host)
	var host := slot_host()
	var runtime: RefCounted = host.source_shop
	var bag: Control = host.hud.lineage_inventory_ui
	host.inventory = {"occupied":1,"other":1}
	var before: Dictionary = host.inventory.duplicate()
	var bought: Dictionary = runtime.buy(1001,1,RUNTIME.Delivery.BAG_OR_BOX)
	check(bought.ok and not bought.get("delivered",true) and runtime.orders().size()==1 and host.inventory==before and host.gold==990,"already overfull bag still defers a new row")
	var snapshot: String = FileAccess.get_sha256(host.path)
	check(not runtime.claim(str(bought.get("order_id",""))).ok and host.inventory==before and runtime.orders().size()==1 and FileAccess.get_sha256(host.path)==snapshot,"already overfull bag cannot claim another row")
	free_slot_host(host)
	# Spending an entire inventory currency stack may reduce the row count
	# even while the final bag is still above the displayed capacity.
	host = slot_host(); runtime = host.source_shop; bag = host.hud.lineage_inventory_ui
	host.inventory = {"cost":10,"occupied":1,"stack":5}
	runtime.payment = {"unit_id":4,"class_id":137,"amount":10}
	runtime.payment_binding = {"name":"cost","record":{"name":"cost","slot":"consumable"}}
	var rows: int = bag._project_entries(host.inventory,host.item_instances,{},{},{}).size()
	bought = runtime.buy(1001,1,RUNTIME.Delivery.BAG_OR_BOX)
	check(bought.ok and bought.get("delivered",false) and runtime.orders().is_empty() and host.inventory=={"occupied":1,"stack":7} and host.gold==1000,"payment can free a row in an already overfull bag")
	check(bag._project_entries(host.inventory,host.item_instances,{},{},{}).size()==rows-1 and not bag.purchase_fits_slots(host.inventory,host.item_instances,{}),"row-reducing purchase need not clear all preexisting overflow")
	free_slot_host(host)

func _button(host: Node2D, at: Vector2, activations: Array) -> Node2D:
	var button: Node2D = BUTTON.new()
	for state: String in ["normal", "pressed", "disabled"]:
		var picture := Control.new()
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(picture)
		button.states[state] = picture
	button.set_source_state("normal")
	button.bind_activation(func() -> Dictionary: activations.append(true); return {"ok": true}, Vector2(100, 40), true)
	button.position = at
	host.add_child(button)
	return button

func _touch(index: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index; event.position = at; event.pressed = down
	return event

func _drag(index: int, at: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index; event.position = at; event.relative = relative
	return event

func router_forwarding() -> void:
	var host := Node2D.new()
	root.add_child(host)
	var activations: Array = []
	var forwarded: Array = []
	var row: Node2D = _button(host, Vector2(100, 200), activations)
	row.set_meta(ROUTER.DRAG_META, func(event: InputEvent) -> void: forwarded.append(event))
	await process_frame
	var router = ROUTER.new()
	var centre := Vector2(150, 180)
	# A tap (no drag) activates the row and the list sees press + release.
	router.route(_touch(2, centre, true), centre, [row])
	router.route(_touch(2, centre, false), centre, [row])
	check(activations.size() == 1 and forwarded.size() == 2, "a tap on a list row activates it; the list sees the press and release")
	# A drag past the slop scrolls (every drag reaches the list) and the release does not activate.
	forwarded.clear()
	router.route(_touch(2, centre, true), centre, [row])
	for step: int in range(1, 5): router.route(_drag(2, centre + Vector2(0, -10 * step), Vector2(0, -10)), centre + Vector2(0, -10 * step), [row])
	var drags: int = forwarded.filter(func(e: InputEvent) -> bool: return e is InputEventScreenDrag).size()
	router.route(_touch(2, centre + Vector2(0, -2), false), centre + Vector2(0, -2), [row])
	check(drags == 4 and activations.size() == 1, "a drag over a list row reaches the list and does not activate the row")
	check(not router.is_capturing(), "the finger is released after the drag")
	# A small wobble (under the slop) still activates.
	router.route(_touch(2, centre, true), centre, [row])
	router.route(_drag(2, centre + Vector2(3, 2), Vector2(3, 2)), centre + Vector2(3, 2), [row])
	router.route(_touch(2, centre + Vector2(3, 2), false), centre + Vector2(3, 2), [row])
	check(activations.size() == 2, "a wobble under %d px still activates" % int(ROUTER.DRAG_SLOP))
	# A button without the meta keeps the old capture (no forwarding).
	var plain_hits: Array = []
	var plain: Node2D = _button(host, Vector2(400, 200), plain_hits)
	await process_frame
	var p := Vector2(450, 180)
	forwarded.clear()
	router.route(_touch(4, p, true), p, [plain])
	router.route(_drag(4, p + Vector2(0, -15), Vector2(0, -15)), p + Vector2(0, -15), [plain])
	router.route(_touch(4, p, false), p, [plain])
	check(forwarded.is_empty() and plain_hits.size() == 1, "a button outside a list keeps its own capture")
	host.queue_free()
	await process_frame

func cart_rules() -> void:
	var raw: Dictionary={"ok":true,"merchant":7,"name":"a","cash":true,"cost":20,"physical":false,"new_stack":true,
		"balance":100,"slots":2,"net":3,"current":85,"capacity":100,"bundle":1,"maximum":5}
	var lines: Dictionary={1:{"raw":raw,"count":3}}
	var candidate: Dictionary=raw.duplicate()
	candidate.name="b"
	check(RUNTIME.cart_limits(candidate,lines,2).maximum==2,"sum exactly fills weight and wallet")
	check(RUNTIME.cart_limits(raw,lines,1).maximum==5,"editing replaces own reservation")
	candidate.balance=99
	check(RUNTIME.cart_limits(candidate,lines,2).maximum==1,"one coin short")
	candidate.balance=100
	candidate.capacity=99
	check(RUNTIME.cart_limits(candidate,lines,2).maximum==1,"one weight unit short")
	candidate.capacity=100
	candidate.slots=1
	check(not RUNTIME.cart_limits(candidate,lines,2).ok,"two new stacks require two slots")
	candidate.new_stack=false
	check(RUNTIME.cart_limits(candidate,lines,2).maximum==2,"existing stack fits with one new slot")
	candidate.physical=true
	candidate.bundle=2
	candidate.slots=4
	check(RUNTIME.cart_limits(candidate,lines,2).maximum==1,"physical lots consume a slot per unit")
	candidate.merchant=8
	check(not RUNTIME.cart_limits(candidate,lines,2).ok,"different merchant rejected")
	candidate.merchant=7
	candidate.cash=false
	check(not RUNTIME.cart_limits(candidate,lines,2).ok,"inventory currency stays single")
	candidate.cash=true
	candidate.slots=50
	candidate.balance=2000
	candidate.capacity=1000
	for id: int in range(2,21):
		var item: Dictionary=raw.duplicate()
		item.name=str(id)
		lines[id]={"raw":item,"count":1}
	check(RUNTIME.cart_limits(candidate,lines,20).ok and not RUNTIME.cart_limits(candidate,lines,21).ok,"twenty original slots still editable at capacity")

class CartPad extends CALCULATOR:
	func _show() -> Dictionary:return {"ok":true}

func calculator_rules() -> void:
	var pad:=CartPad.new()
	pad._scene=Node2D.new()
	pad._stage_order=func(_count: int,_target: int,_limits: Dictionary) -> Dictionary:return {}
	pad._count_max=100
	pad.maximum=100
	pad._purchase={"net":9,"gross":9,"capacity":1000,"current":319,"maximum":100,"scale":1,"bundle":3}
	for preset: int in [0,499,829]:
		pad._fresh=true
		pad.target_permille=0
		pad.cart_quantity(3,preset)
		var shown: int=3 if preset==0 else (20 if preset==499 else 56)
		check(pad.volume_text()==str(shown),"displayed quantity before manual edit "+str(preset))
		pad.step(-1)
		check(pad.selected_lots()==shown-1 and pad.target_permille==0,"one lot less than displayed")
		pad.cart_quantity(3,preset)
		pad.press_digit(2)
		check(pad.selected_lots()==2 and pad.target_permille==0,"typed 2 always means two bundles, never 2 points")
	pad._scene.free()
	pad._scene=null
	var keypad = CALCULATOR.new()
	check(keypad.configure(FakePack.new()).get("member") == CALCULATOR.ROOT, "the keypad fails closed without Common_Calculator")
	check(CALCULATOR.ROOT == "UI/CommonUi/Common_Calculator.csb", "the keypad is the original Common_Calculator")
	keypad.maximum = 25
	keypad.value = 1
	keypad.press_digit(3)
	check(keypad.value == 3, "the first digit replaces the shown count")
	keypad.press_digit(7)
	check(keypad.value == 25, "the count stops at the maximum (37 -> 25)")
	keypad.press_back()
	check(keypad.value == 2, "← drops the last digit")
	keypad.press_max()
	check(keypad.value == 25, "최대 sets the maximum")
	keypad.step(1)
	check(keypad.value == 25, "+ stays at the maximum")
	keypad.step(-1)
	check(keypad.value == 24, "- lowers by one")
	keypad.value = 0
	check(keypad.select().get("refused") == "count_zero", "확 인 refuses a zero count")
	# The keypad's malformed sound/text-id user data is metadata only (the
	# same reading as the floor-drop keypad, PR #647).
	var scene_text: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	check(scene_text.contains("custom={\"touchsoundid\":unquoted.get_string(1),\"textid\":unquoted.get_string(2)}"), "the keypad's touchsoundid/textid typo is read as its two metadata strings")

func sources() -> void:
	var store: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_store_window.gd")
	check(store.contains("buy_merchant\",id,amount,Runtime.Delivery.BAG,most)"), "an NPC 상점 purchase goes straight into the bag (or is refused)")
	check(store.contains("calculator.open(") and store.contains("forward_drag("), "the NPC 상점 uses the original keypad and forwards row drags")
	var shop: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_shop_window.gd")
	check(shop.contains("\"buy\",id,amount,Runtime.Delivery.BAG_OR_BOX)") and shop.contains("calculator.open("), "a 유료 상점 purchase uses the keypad and game currency, bag or 보관함")
	check(shop.contains("MarketDisplayCategoryType") and shop.contains("DisplayOnBmShopCategory"), "유료 상점 tabs are the original BM shop categories")
	check(not shop.contains("confirm_action") and not store.contains("confirm_action"),"missing original store keypads never open a substitute purchase confirmation")
	var runtime: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(runtime.contains("enum Delivery {BOX, BAG, BAG_OR_BOX}") and runtime.contains("next.orders[order_id].status = \"claimed\""), "payment and delivery share one save")
	for path: String in ["res://scripts/ui/original_ui/source_main_calculator.gd", "res://scripts/ui/original_ui/source_main_shop_window.gd", "res://scripts/ui/original_ui/source_main_store_window.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		check(not text.contains("Image.create") and not text.contains("draw_rect") and not text.contains("Image.new"), "no picture is drawn: " + path.get_file())
	# 2026-11-20: refusal above the window, original words, draw offers.
	var hud_text: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(hud_text.contains("_system_message_scene.z_index=SYSTEM_MESSAGE_Z") and preload("res://scripts/ui/original_ui/source_main_hud.gd").SYSTEM_MESSAGE_Z > 170, "the system message is drawn over every original window (z %d > 170)" % preload("res://scripts/ui/original_ui/source_main_hud.gd").SYSTEM_MESSAGE_Z)
	check(SHOP_WINDOW.DIAMOND_SHORT_DESC == 268491 and shop.contains("reason==SHORT_REASON:reason=shortage_text(id)"), "다이아 부족 uses the client's DescData 268491 line")
	check(not SHOP_WINDOW._has_final("마일리지") and SHOP_WINDOW._has_final("명예 코인") and not SHOP_WINDOW._has_final(""), "the particle follows the currency name (마일리지가 / 명예 코인이)")
	check(RUNTIME.DRAW_UNIT == 35 and runtime.contains("inventory_tickets.market_draw_quote(draws)") and runtime.contains("inventory_tickets.market_draw(plan"), "draw offers (UnitID 35) are drawn through the original pool engine")
	var eleven: Array = [{"product_id": 1, "pool_id": 9, "count": 10}]
	RUNTIME._named_bonus_draw("상급 성물 뽑기 11회", eleven, 1)
	check(eleven.size() == 2 and int(eleven[1].count) == 1 and int(eleven[1].pool_id) == 9, "11회 with a 10-card product draws the named 11th from the same pool (TWILIGHT 근사)")
	var one: Array = [{"product_id": 1, "pool_id": 9, "count": 1}]
	RUNTIME._named_bonus_draw("상급 성물 뽑기 1회", one, 1)
	var twice: Array = [{"product_id": 1, "pool_id": 9, "count": 20}]
	RUNTIME._named_bonus_draw("상급 성물 뽑기 11회", twice, 2)
	check(one.size() == 1 and twice.size() == 2 and int(twice[1].count) == 2, "1회 is unchanged; 11회 x2 adds two")
	check(shop.contains("fit_list(_tab_content,TAB_BAR_WIDTH)") and shop.contains("fit_list(content,LIST_SIZE.x)"), "the tab bar and the card list end at the shown screen")
	# No real payment path.
	check(not shop.contains("OS.shell_open") and not shop.contains("billing"), "the 유료 상점 has no real payment")

## --- Real pack, actual Main ---------------------------------------------------

func _find_script(node: Node, file: String) -> Node:
	var script: Variant = node.get_script()
	if script != null and str(script.resource_path).ends_with(file): return node
	for child: Node in node.get_children():
		var found: Node = _find_script(child, file)
		if found != null: return found
	return null

func touch(point: Vector2, down: bool, index: int = 3) -> void:
	root.push_input(_touch(index, point, down), true)

func drag(from: Vector2, to: Vector2, steps: int = 8, index: int = 3) -> void:
	touch(from, true, index)
	await process_frame
	var last: Vector2 = from
	for step: int in range(1, steps + 1):
		var at: Vector2 = from.lerp(to, float(step) / float(steps))
		root.push_input(_drag(index, at, at - last), true)
		last = at
		await process_frame
	touch(to, false, index)
	await process_frame

func tap(point: Vector2) -> void:
	touch(point, true)
	await process_frame
	touch(point, false)
	await process_frame

static func button_point(node: Variant) -> Vector2:
	var button: Variant = node.get_meta("source_button") if node is Node and is_instance_valid(node) and node.has_meta("source_button") else (node if node is Node2D and node.has_method("handle_native_touch") else null)
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	if not area is Control: return Vector2.INF
	return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)

## Other Main scenarios also buy their inputs from the NPC. The calculator
## now stages the order on packs that carry the manual Store_Cart layout.
static func confirm_cart(tree: SceneTree, window: Object) -> void:
	if not window._manual or window.order.pending.is_empty():return
	await tree.process_frame
	var point: Vector2=button_point(window.order.scene.source_nodes.get(35228))
	if not point.is_finite():
		push_error("original Store_All/Btn_Confirm has no input area")
		return
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=point
		event.index=42
		event.pressed=down
		tree.root.push_input(event,true)
		await tree.process_frame

## A stack sale asks once more with its total (source_main_store_window
## _sale_review): touches 확인 on every page, or 취소. False when none is open.
static func confirm_sale(tree: SceneTree, hud: Node, accept: bool = true) -> bool:
	var asked: bool = false
	var controller: Variant = hud.get("original_main_ui_controller")
	var store: Variant = controller.get("_store_window") if is_instance_valid(controller) else null
	if store != null and store.is_open() and not store.sell_list.lines.is_empty():
		var sell: Control = store.sell_list.scene.source_nodes[33372].get_meta("source_button")._input_area
		await _press(tree, sell)
	for page: int in 8:
		var dialog: Node = hud.get_node_or_null("Root/TwilightConfirmation")
		# The purchase result window that follows takes the same node name.
		if not is_instance_valid(dialog) or not dialog.is_visible_in_tree() or not "confirm_button" in dialog: return asked
		asked = true
		await _press(tree, dialog.confirm_button if accept else dialog.cancel_button)
	return asked

## The bag of a store just opened fills over a few frames.
static func bag_ready(tree: SceneTree, store: Variant) -> bool:
	for turn: int in 600:
		if store == null or not store.is_open(): return false
		if not store._loading: return true
		await tree.process_frame
	return false

static func _press(tree: SceneTree, button: Control) -> void:
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = tree.root.get_final_transform() * point
		event.index = 42
		event.pressed = down
		tree.root.push_input(event,false)
		await tree.process_frame

static func first_button(node: Node, visible_only: bool = false) -> Variant:
	if visible_only and node is CanvasItem and not (node as CanvasItem).visible: return null
	if node.has_meta("source_button"): return node
	for child: Node in node.get_children():
		var found: Variant = first_button(child, visible_only)
		if found != null: return found
	return null

## The first button of `node` the HUD router can give a press (Common_Slot
## controls stay PointerTransfer's): a store row's Btn_Calculator.
static func routable_button(node: Node) -> Variant:
	var found: Array = []
	preload("res://scripts/ui/original_ui/source_main_hud.gd")._collect_native_buttons(node, found)
	return _owner_of(node, found)

static func _slot_root(node: Node) -> Node:
	if node.has_meta("source_slot_routed"): return node
	for child: Node in node.get_children():
		var hit: Node = _slot_root(child)
		if hit != null: return hit
	return null

static func _owner_of(node: Node, found: Array) -> Variant:
	if node is CanvasItem and not (node as CanvasItem).visible: return null
	if node.has_meta("source_button") and found.has(node.get_meta("source_button")) and node.get_meta("source_button").call("_input_available"): return node
	for child: Node in node.get_children():
		var hit: Variant = _owner_of(child, found)
		if hit != null: return hit
	return null

static func _calculator_button(row: Node) -> Node:
	if row.has_meta("source_slot_routed"):return null
	if row.has_meta("source_button") and row.get_meta("source_button").call("_input_available"):return row
	for child: Node in row.get_children():
		var button: Node=_calculator_button(child)
		if button!=null:return button
	return null

## The keypad button named `name` of an open keypad.
static func keypad_point(keypad: RefCounted, suffix: String) -> Vector2:
	var located: Dictionary = preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(keypad.get("_scene"), keypad.get("_out"), suffix)
	if not located.get("ok", false): return Vector2.INF
	return button_point(located.player.source_nodes.get(located.offset))

## Which original button the HUD router would give a press at `point`.
static func hit_report(ctl: Object, point: Vector2, wanted: Variant) -> Dictionary:
	var found: Array = []
	ctl.call("_collect_native_buttons", ctl.get("_coordinates"), found)
	var want: Variant = wanted.get_meta("source_button") if wanted is Node and wanted.has_meta("source_button") else null
	var hits: Array = []
	for button: Variant in found:
		if not is_instance_valid(button): continue
		if button.call("_hit_viewport", point):
			var owner: Node = button.get_parent()
			while owner != null and not owner.has_meta("original_ui_source"): owner = owner.get_parent()
			hits.append({"wanted": button == want, "available": button.call("_input_available"), "source": owner.get_meta("original_ui_source") if owner != null else {}})
		if hits.size() >= 4: break
	var clips: Array = []
	if want is Node2D:
		var area: Variant = want.get("_input_area")
		if area is Control: clips.append({"self": str((area as Control).get_global_rect()), "contains": want.call("_control_contains", area, point)})
		var ancestor: Node = area.get_parent() if area is Control else null
		while ancestor != null:
			if ancestor is Control and (ancestor as Control).clip_contents: clips.append({"clip": str((ancestor as Control).get_global_rect()), "name": str(ancestor.name), "contains": want.call("_control_contains", ancestor, point)})
			ancestor = ancestor.get_parent()
	return {"point": str(point), "wanted_found": found.has(want), "hits": hits, "clips": clips}

func real_main() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 120: await process_frame
	var picker: Node = _find_script(root, "renewal_class_select.gd")
	if picker != null:
		picker.call("_choose", "기사")
		if picker.has_method("_choose_gender"): picker.call("_choose_gender", 1)
		picker.call("_confirm")
	else: preload("res://tests/qa_class_selection.gd").enter_game(world)
	await preload("res://tests/qa_class_selection.gd").wait_for_aden_source(self, world)
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	if not world.current523_aden_source_active() or not is_instance_valid(ctl) or not ctl.call("can_open_shop_window"):
		evidence["real_main"] = "original 523 map / original UI pack not installed: Main part skipped"
		world.queue_free(); for frame: int in 3: await process_frame
		return
	world.save_timer = -100000
	var here: Dictionary = world.orim_current_land()
	if int(here.get("land_id", -1)) != 4 or absi(int(here.cell[0]) - GIRAN.x) > 30 or absi(int(here.cell[1]) - GIRAN.y) > 30:
		# Until the Giran start (#631) is on main: walk the character to Giran's
		# original restart point (Locations473) on the same Land 4 field.
		var entered: bool = world.call("_aden_play_controller").enter_source_land(4, [GIRAN.x - 5, GIRAN.y - 5, GIRAN.x + 5, GIRAN.y + 5], world.ITEM523_TELEPORT_WAIVE.duplicate())
		for frame: int in 60: await process_frame
		evidence["giran_entry"] = {"entered": entered, "problem": str(world.call("_aden_play_controller").get("problem"))}
	here = world.orim_current_land()
	evidence["land"] = here
	var cell: Array = here.get("cell", [0, 0]) if here.get("cell") is Array else [0, 0]
	if not check(int(here.get("land_id", -1)) == 4 and absi(int(cell[0]) - GIRAN.x) <= 30 and absi(int(cell[1]) - GIRAN.y) <= 30, "the character stands in Giran town (%s)" % str(here)):
		world.queue_free(); for frame: int in 3: await process_frame
		return
	await npc_store(world, ctl)
	if not "--store-only" in OS.get_cmdline_user_args():await cash_shop(world, ctl)
	world.queue_free()
	for frame: int in 3: await process_frame

# Pass through the real file-backed UI reader. Count just the layout,
# independently of Store_All's pruned executable scene.
class StoreReads extends RefCounted:
	var source: RefCounted
	var count: int=0

	func read(key: String) -> Variant:
		if key=="l:UI/Store/Store_All.csb":count+=1
		return source.read(key)

func npc_store(world: Node, ctl: Object) -> void:
	var hud: Node = world.hud
	var merchants: Array = []
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		var at: Array = npc.get("source_position", [])
		if "shop" in npc.get("source523_actions", []) and at.size() == 2 and absi(int(at[0]) - GIRAN.x) <= 60 and absi(int(at[1]) - GIRAN.y) <= 60: merchants.append(npc)
	evidence["giran_merchants"] = merchants.map(func(n: Dictionary) -> Array: return [n.id, n.name])
	if not check(not merchants.is_empty(), "Giran town has an original merchant NPC (SellList)"): return
	var merchant_point: Vector2
	var reload_path: String="user://store_reopen_check.json"
	if "--check-store-reload" in OS.get_cmdline_user_args():
		var expected: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(reload_path))
		evidence["reload"]=[world.gold,world.inventory.get(expected.key,0)]
		check(int(expected.gold)==world.gold and int(expected.count)==world.inventory.get(expected.key,0),"relaunch restores the paid order exactly once")
		if expected.has("second"):
			check(int(expected.other_count)==world.inventory.get(expected.second,0) and int(expected.revision)==world.source_shop.state.revision,"second product and single cart revision survive relaunch")
	else:
		world.gold = 5000000
		world._update_hud()
	var window: Object = null
	var opened: Dictionary = {}
	var npc: Dictionary = {}
	for candidate: Dictionary in merchants:
		var position:=Vector2(float(candidate.position[0]),float(candidate.position[1]))
		world.player.global_position=position+Vector2(40,0)
		world.player.camera.reset_smoothing()
		world.player.camera.force_update_scroll()
		for frame: int in 3:await process_frame
		# A drawn pixel of this merchant's body (displayed_body_pick, 4b355077):
		# 28 px above the feet can land on a neighbour (the 혈맹 상인).
		var point: Vector2=preload("res://tests/npc_touch_point.gd").screen_point(root,world,candidate)
		if not root.get_visible_rect().has_point(point):continue
		merchant_point=point
		evidence["npc_touch"]=[candidate.id,str(point)]
		var reads:=StoreReads.new()
		reads.source=ctl._pack._records
		if reads.source!=null:ctl._pack._records=reads
		await tap(point)
		for frame: int in 5:await process_frame
		opened = hud.original_main_ui_status.get("store_window", {})
		window = ctl.get("_store_window")
		if reads.source!=null:
			ctl._pack._records=reads.source
			evidence["store_layout_reads"]=reads.count
			check(reads.count<=1,"the manual cart and MAX must share Store_All layout")
		if window != null and window.is_open() and not window.goods().is_empty(): npc = candidate; break
		if window != null: window.close()
		hud.call("_close_workspace")
		for frame: int in 2: await process_frame
	evidence["store_open"] = opened
	if not check(window != null and window.is_open() and opened.get("handled", false), "touching the Giran merchant opens the original Store_All window"): return
	if not check(is_instance_valid(window.weight_max.scene),"original Nd_Max mounts from Store_All layout "+str(window.last_result.get("weight_max"))):return
	var faces: Dictionary=window.weight_max.scene.source_nodes
	for step: Array in [[45872,499],[44512,829],[43152,0]]:
		var point: Vector2=button_point(faces[step[0]])
		if not check(point.is_finite() and faces[step[0]].is_visible_in_tree(),"visible original MAX face "+str(step[0])):return
		await tap(point)
		if not check(window.weight_max.target==step[1] and not window.calculator.is_open(),"Store_All switch via HUD "+str(step[1])):return
	var manual: bool=window.last_result.get("original_purchase",false)
	if "--store-only" in OS.get_cmdline_user_args():check(manual,"installed Store_Sale and Store_Cart required")
	if manual:
		var initial: Node2D=window.order.scene.project_player([66288]).player
		var tabs: Dictionary=initial.source_nodes
		check(tabs[1268].get_meta("source_text").source_lines[0]=="상품 리스트" and tabs[1268].is_visible_in_tree(),"original sale title")
		check(tabs[10920].get_meta("source_sprite").texture!=null and tabs[10920].is_visible_in_tree(),"active tab atlas frame")
		check(not window._scene.source_nodes.has(65764),"automatic order screen is absent from manual mode")
		if "--check-store-reload" in OS.get_cmdline_user_args():
			check(window.order.pending.is_empty() and window.weight_max.target==0 and not window.calculator.is_open(),"reopening the merchant after relaunch has no pending payment")
			window.close()
			hud.call("_close_workspace")
			return
		check(await bag_ready(self,window) and window._tab=="all","the 전체 tab of the bag fills by itself")
		for pair: Array in [[5156,"equip"],[1668,"etc"],[8648,"all"]]:
			var sale: Node2D=window.order.scene.project_player([66288]).player
			await tap(button_point(sale.source_nodes[pair[0]]))
			if not check(window.order.tab==pair[1],"manual category "+str(pair[1])):return
			if pair[1]!="all":check(window.goods().all(func(row:Dictionary)->bool:return row.equipment==(pair[1]=="equip")),"product category filter")
		faces=window.weight_max.scene.source_nodes
	var goods: Array = window.goods()
	evidence["store"] = {"npc": npc.get("name", ""), "goods": goods.size(), "first": goods.slice(0, 6)}
	check(goods.size() >= 3 and goods.all(func(g: Dictionary) -> bool: return int(g.class_id) > 0), "the merchant lists its original MerchantGoods rows")
	var index: int = -1
	for at: int in goods.size():
		if bool(goods[at].ok) and int(goods[at].price) > 0 and int(goods[at].price) * 3 <= int(world.gold): index = at; break
	if not check(index >= 0, "a priced product can be bought"): return
	if manual and "--multi-cart" in OS.get_cmdline_user_args():
		if "--cart-pages" in OS.get_cmdline_user_args():
			await cart_pages(world,window,merchant_point)
			return
		await cart_case(world,window,goods,reload_path)
		window.close()
		hud.call("_close_workspace")
		return
	# The old route (before this fix): buy_merchant's default 보관함 delivery
	# left the bag unchanged (the user saw "구매가 안돼").
	var old_name: String = str(goods[index].name)
	var old_bag: int = int(world.inventory.get(old_name, 0))
	var old_route: Dictionary = world.source_shop.buy_merchant(int(goods[index].id), 1)
	evidence["old_box_route"] = {"result_reason": str(old_route.get("reason", "")), "bag_before": old_bag, "bag_after": int(world.inventory.get(old_name, 0)), "pending": world.source_shop.orders().size()}
	check(old_route.get("ok", false) and int(world.inventory.get(old_name, 0)) == old_bag and world.source_shop.orders().size() == 1, "repro: the old route paid and left the goods in the 보관함, not the bag")
	if old_route.get("ok", false):
		var received: Dictionary=world.source_shop.claim(str(old_route.order_id))
		check(received.ok,"claim the pending purchase")
		var exact: int=world._inventory_weight_units()
		var published: int=roundi(float(hud.character_state.carried_points)*int(world.carried_weight.scale))
		check(exact==published,"claimed weight visible before the next purchase")
		print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"combined.claim","units":exact,"published":published}))
	# Drag the list by a row button (the whole list is row buttons).
	var list: Object = window.get("_list")
	var content: Node2D = list.content
	var row_button: Variant = first_button(content)
	var start: Vector2 = button_point(row_button)
	var before_y: float = content.position.y
	await drag(start, start + Vector2(0, -150))
	var scrolled: bool = not is_equal_approx(list.content.position.y, before_y) if is_instance_valid(list.content) else false
	evidence["store_drag"] = {"before": before_y, "after": list.content.position.y if is_instance_valid(list.content) else null, "rows": goods.size()}
	if goods.size() > 6: check(scrolled, "dragging a product row scrolls the goods list")
	check(not window.calculator.is_open(), "the drag does not open a purchase")
	# Drag back from inside the list (the finger lands on another row).
	await drag(start, start + Vector2(0, 150))
	evidence["store_drag_back"] = list.content.position.y if is_instance_valid(list.content) else null
	check(is_instance_valid(list.content) and is_equal_approx(list.content.position.y, before_y), "dragging back down returns the list to its top")
	# Tap the row's product picture slot -> the keypad.
	for frame: int in 3: await process_frame
	content = list.content
	var row_scene: Node = content.get_child(index)
	var calculator_button: Node=_calculator_button(row_scene)
	var unit_quote: Dictionary=world.source_shop.quote_merchant(int(goods[index].id),1)
	if manual:
		var funds: int=world.gold
		world._finish_background_save(true)
		var before_cancel: String=FileAccess.get_sha256(world.save_path())
		var stock: Dictionary=world.inventory.duplicate(true)
		await tap(button_point(faces[44512]))
		await tap(button_point(row_scene.source_nodes[4444]))
		if not check(window.calculator.is_open() and window.calculator.target_permille==829,"manual row and MAX 82.9"):return
		evidence["cancel_lots"]=window.calculator.selected_lots()
		await tap(keypad_point(window.calculator,"Btn_Cancel"))
		check(window.order.pending.is_empty() and world.gold==funds and world.inventory==stock and FileAccess.get_sha256(world.save_path())==before_cancel,"cart cancellation preserves save, balance and stock")
		await tap(button_point(faces[43152]))
	elif unit_quote.get("ok",false) and world.source_shop.bag_limits(unit_quote).get("gross",0)>0:
		if not check(calculator_button!=null,"row contains its original calculator button"):return
		var before_payment: int=world.gold
		if world.source_shop.bag_limits(unit_quote).net>0:
			await tap(button_point(faces[45872]))
			await tap(button_point(calculator_button))
			if not check(window.calculator.is_open() and window.calculator.target_permille==499,"shop preset reaches original calculator"):return
			await tap(keypad_point(window.calculator,"Btn_Cancel"))
			await tap(button_point(faces[47232]))
			check(window.weight_max.target==0 and world.gold==before_payment,"cancel and unselect without purchase")
		await tap(button_point(calculator_button))
		if not check(window.calculator.is_open() and window.calculator.by_weight and window.calculator.value==0,"calculator tap opens weight mode without ordering"):return
		await tap(keypad_point(window.calculator,"Btn_Max"))
		if unit_quote.ok and world.source_shop.bag_limits(unit_quote).net>0:
			check(window.calculator.target_permille==499,"MAX first target")
			await tap(keypad_point(window.calculator,"Btn_Max"))
			check(window.calculator.target_permille==829,"MAX second target")
			if window.calculator.selected_lots()>0:
				await tap(keypad_point(window.calculator,"Btn_Select"))
				if not check(keypad_point(window.calculator,"Btn_Yes").is_finite() and world.gold==before_payment,"original purchase preview before debit"):return
		else:check(window.calculator.selected_lots()>0,"maximum weight resolves whole lots")
		await tap(keypad_point(window.calculator,"Btn_Cancel"))
		check(not window.calculator.is_open() and world.gold==before_payment,"weight cancellation leaves payment untouched")
	var slot_root: Node = _slot_root(row_scene)
	var tapped: Variant = routable_button(slot_root) if slot_root != null else null
	check(tapped != null, "the row's product picture slot (Common_Slot) is handed to the router")
	if tapped == null: tapped = routable_button(row_scene)
	evidence["row_hit"] = hit_report(ctl, button_point(tapped), tapped)
	await tap(button_point(tapped))
	for frame: int in 2: await process_frame
	if not check(window.calculator.is_open(), "tapping a product opens the original quantity keypad (Common_Calculator)"):
		evidence["store_direct"] = window.call("_buy_requested", index)
		evidence["store_keypad"] = window.calculator.last_result
	if not window.calculator.is_open(): return
	check(not window.calculator.by_weight,"product picture still opens quantity mode")
	var gold_before: int = int(world.gold)
	var bag_before: Dictionary = world.inventory.duplicate(true)
	var name: String = str(goods[index].name)
	await tap(keypad_point(window.calculator, "Nd_Keypad/Btn_No_3"))
	check(window.calculator.value == 3, "keypad digit taps set the count (%d)" % window.calculator.value)
	await tap(keypad_point(window.calculator, "Btn_Select"))
	for frame: int in 5: await process_frame
	if manual:
		if not check(window.order.pending.get("count")==3 and world.gold==gold_before,"calculator stages three without paying"):return
		var cart: Dictionary=window.order.scene.project_player([66852]).player.source_nodes
		check(cart[220].position.distance_to(Vector2(-168,203))<0.01 and cart[968].position.distance_to(Vector2(199,176))<0.01,"bill and weight keep authored anchors")
		check(window.order.scene.source_nodes[35228].position.distance_to(Vector2(396,270))<0.01,"Store_All original checkout anchor")
		var bill: String=cart[220].get_meta("source_text").source_lines[0]
		var ratio: String=cart[968].get_meta("source_text").source_lines[0]
		check(cart[220].is_visible_in_tree() and bill.begins_with(window.price_text(int(goods[index].price)*3)),"cart bill reflects three lots")
		check(cart[968].is_visible_in_tree() and ratio.ends_with("%"),"cart percentage visible")
		evidence["cart"]=[bill,ratio]
		var cart_button: Variant=routable_button(window.order._slot)
		if not check(cart_button!=null,"selected cart slot has an input"):return
		await tap(button_point(cart_button))
		if not check(window.calculator.is_open() and not window.calculator.by_weight and window.calculator.selected_lots()==3,"cart slot reopens its quantity"):return
		await tap(keypad_point(window.calculator,"Btn_Cancel"))
		check(world.gold==gold_before and window.order.pending.count==3,"cancel editing retains quote")
		await tap(button_point(window.order.scene.source_nodes[35228]))
	var bought: Dictionary = window.get("last_purchase")
	var unit: int = int(goods[index].price)
	evidence["store_purchase"] = {"name": name, "unit": unit, "result": bought.duplicate(true), "gold": [gold_before, world.gold], "bag": [bag_before.get(name, 0), world.inventory.get(name, 0)]}
	check(bought.get("ok", false) and bought.get("delivered", false), "확 인 buys: " + str(bought.get("reason", "")))
	check(int(world.gold) == gold_before - unit * 3, "the adena price x3 is paid (%d -> %d)" % [gold_before, int(world.gold)])
	var amount: int = int(world.source_shop.state.orders.get(str(bought.get("order_id", "")), {}).get("goods", [{}])[0].get("amount", 0))
	# With the original pack a native item's bag key carries its identity
	# (" · 원본#<ItemClassID>"); the row shows only the display name.
	var bag_key: String = str(bought.get("name", name))
	check(bag_key == name or bag_key.begins_with(name + " · 원본#"), "the delivered bag key is the listed product (%s -> %s)" % [name, bag_key])
	evidence["store_purchase"]["bag"] = [bag_before.get(bag_key, 0), world.inventory.get(bag_key, 0)]
	check(amount > 0 and int(world.inventory.get(bag_key, 0)) == int(bag_before.get(bag_key, 0)) + amount, "the goods are in the bag, stacked on the same item (%s +%d)" % [bag_key, amount])
	check(world.source_shop.orders().is_empty(), "no 보관함 order is left behind")
	if manual:
		var before: int=world.gold
		var held: int=world.inventory[bag_key]
		await tap(button_point(window._list.content.get_child(index).source_nodes[4444]))
		await tap(keypad_point(window.calculator,"Btn_Select"))
		for offset: int in [54356,52960,51556]:
			await tap(button_point(window.order.scene.source_nodes[offset]))
		var queued: Dictionary=window.order.pending
		if not check(not queued.is_empty() and queued.count==mini(1111,int(queued.limits.maximum)) and world.gold==before,"batch controls obey live capacity"):return
		# Another price than the shown one refuses. A changed wallet does not
		# (shop_while_hunting_main_test).
		queued.raw=queued.raw.merged({"cost":int(queued.raw.cost)-1},true)
		await tap(button_point(window.order.scene.source_nodes[35228]))
		check(not window.last_purchase.ok and window.last_purchase.reason==RUNTIME.CHANGED and world.gold==before and world.inventory[bag_key]==held and window.order.pending.is_empty(),"another price than the shown one rejects the ordinary cart")
		await tap(button_point(window.weight_max.scene.source_nodes[45872]))
		await tap(button_point(window._list.content.get_child(index).source_nodes[4444]))
		var lots: int=window.calculator.selected_lots()
		if not check(window.calculator.is_open() and window.calculator.target_permille==499,"manual row and MAX 49.9"):return
		var limits: Dictionary=world.source_shop.bag_limits(world.source_shop.quote_merchant(int(goods[index].id),1))
		check(lots==RUNTIME.weight_lots(limits,499),"weight quote matches the player's live bag")
		await tap(keypad_point(window.calculator,"Btn_Select"))
		if lots==0:
			check(window.calculator.is_open() and window.order.pending.is_empty() and world.gold==before,"over target cannot submit an empty order")
			await tap(keypad_point(window.calculator,"Btn_Cancel"))
			evidence["over_target"]=true
		else:
			if not check(window.order.pending.get("count")==lots and world.gold==before,"review cart before debit"):return
			var pricing: Dictionary=window.order.scene.project_player([66852]).player.source_nodes
			evidence["weight_review"]=[pricing[220].get_meta("source_text").source_lines[0],pricing[968].get_meta("source_text").source_lines[0]]
			await tap(button_point(window.order.scene.source_nodes[35228]))
			check(world.gold==before-lots*unit and world.inventory[bag_key]==held+lots*int(goods[index].bundle),"cart checkout settles exact weight lots")
			evidence["weight_purchase"]=[lots,world.gold,world.inventory[bag_key]]
		check(window.order.pending.is_empty(),"paid cart is empty")
		if "--store-only" in OS.get_cmdline_user_args():
			var record:=FileAccess.open(reload_path,FileAccess.WRITE)
			record.store_string(JSON.stringify({"key":bag_key,"count":world.inventory[bag_key],"gold":world.gold}))
			record.close()
	window.close()
	hud.call("_close_workspace")
	for frame: int in 3: await process_frame

## 카드&장비 (first tab): 다이아 0 -> the client's refusal above the window;
## funded -> the draw card -> keypad -> 확 인 -> drawn from the original pool.
func draw_offer(world: Node, ctl: Object, window: Object) -> void:
	window.select_tab(0)
	for frame: int in 3: await process_frame
	var products: Array = window.call("_products")
	var at_card: int = -1
	for at: int in products.size():
		for relation: Dictionary in world.source_shop.catalog._related("MarketPurchaseProduct", int(products[at].id)):
			if int(world.source_shop.catalog.record("MarketProduct", int(relation.MarketProductID)).get("UnitID", 0)) == RUNTIME.DRAW_UNIT: at_card = at
		if at_card >= 0: break
	if not check(at_card >= 0, "카드&장비 lists an original draw offer"): return
	var saved_diamonds: int = int(world.inventory.get("다이아", 0))
	world.inventory["다이아"] = 0
	# The list is virtual: the built card of that product (first tab, scrolled to the start).
	var built: Dictionary = window.get("_cards")
	if not check(built.has(at_card), "the draw offer's card is built"): return
	var card: Variant = routable_button(built[at_card])
	await tap(button_point(card))
	for frame: int in 3: await process_frame
	var message: Dictionary = world.hud.original_main_ui_status.get("system_message", {})
	var scene: Variant = ctl.get("_system_message_scene")
	evidence["draw_refusal"] = {"text": message.get("text", ""), "z": scene.z_index if scene is Node2D else -1}
	check(not window.calculator.is_open() and str(message.get("text", "")) == "보유한 다이아가 부족하여 아이템을 구매할 수 없습니다.", "다이아 0: the client's own refusal line (%s)" % str(message.get("text", "")))
	check(scene is Node2D and (scene as Node2D).visible and (scene as Node2D).z_index > int(window.get("_scene").z_index), "the refusal is drawn above Shop_All")
	var band: Variant = null
	for line: String in ["안내 바탕 확인", "두 번째 안내", "세 번째 안내"]:
		world.hud.show_message(line)
		scene = ctl.get("_system_message_scene")
		band = ctl.get("_message_band")
		check(band is Node2D and (band as Node2D).visible and (band as Node2D).get_index() < (scene as Node2D).get_index(), "over the open window it stands on the client's notice band (%s)" % line)
	ctl._back_system_message("")
	check(ctl.get("_message_band") == null and not (band as Node2D).visible, "no message, no band")
	world.inventory["다이아"] = 100000
	var cards_before: Dictionary = world.card_draw_fusion.export_state()
	await tap(button_point(routable_button(built[at_card])))
	for frame: int in 2: await process_frame
	if not check(window.calculator.is_open(), "a funded draw card opens the keypad"): return
	await tap(keypad_point(window.calculator, "Btn_Select"))
	check(await confirm_sale(self, world.hud), "the draw is asked once more")
	for frame: int in 5: await process_frame
	var bought: Dictionary = window.get("last_purchase")
	evidence["draw_purchase"] = {"name": bought.get("name", ""), "reason": bought.get("reason", ""), "draws": bought.get("draw_results", []).size(), "diamonds": world.inventory.get("다이아", 0)}
	check(bought.get("ok", false) and bought.get("draw_results", []).size() >= 1, "the draw offer is bought and drawn: " + str(bought.get("reason", "")))
	check(world.card_draw_fusion.export_state() != cards_before, "the drawn cards are owned")
	# As a player: two quick taps turn the cards, they close, then the next
	# draw at once by touches a frame apart. Each 확인 is taken, each paid once.
	var drawn: RefCounted = ctl.feature_window("card_gacha_result")
	if check(drawn != null and drawn.is_open(), "the draw result stands over the shop"):
		# On 모두 확인.
		var free: Vector2 = root.get_visible_rect().size * Vector2(0.5, 0.93)
		for down: bool in [true, false, true, false]:
			var event := InputEventScreenTouch.new()
			event.position = free
			event.pressed = down
			root.push_input(event, true)
		await preload("res://tests/support/touch_calm.gd").wait(self)
		check(drawn.is_open() and not drawn.skippable(), "two quick taps turn every card")
		drawn._close_requested()
		await preload("res://tests/support/touch_calm.gd").wait(self)
		check(not drawn.is_open(), "the result closes")
		var paid: int = int(world.inventory["다이아"])
		var price: int = 100000 - paid
		built = window.get("_cards")
		await tap(button_point(routable_button(built[at_card])))
		if check(window.calculator.is_open(), "the shop takes the next touch"):
			await tap(keypad_point(window.calculator, "Btn_Select"))
			check(await confirm_sale(self, world.hud), "the second draw is asked once more")
			for frame: int in 5: await process_frame
			check(not is_instance_valid(world.hud.get_node_or_null("Root/TwilightConfirmation")) and int(world.inventory["다이아"]) == paid - price and price > 0, "the second draw is paid once (%d, %d)" % [price, paid - int(world.inventory["다이아"])])
	var stage: Variant = world.hud.get("card_reveal_stage")
	if is_instance_valid(stage):
		stage.emit_signal("finished"); stage.queue_free()
	# The result covers the 상점: a player closes it before the next purchase.
	if drawn != null and drawn.is_open(): drawn.close()
	for frame: int in 3: await process_frame
	world.inventory["다이아"] = saved_diamonds
	window.set("last_purchase", {})

func cash_shop(world: Node, ctl: Object) -> void:
	var hud: Node = world.hud
	hud.open_shop()
	for frame: int in 5: await process_frame
	var status: Dictionary = hud.original_main_ui_status.get("shop_window", {})
	var window: Object = ctl.get("_shop_window")
	evidence["shop_window"] = status
	if not check(window.is_open() and status.get("handled", false), "상점 opens the original Shop_All window"): return
	var tabs: Array = window.tabs
	evidence["tabs"] = tabs.map(func(t: Dictionary) -> Array: return [t.id, t.name, t.products.size()])
	check(tabs.size() >= 5 and int(status.get("tabs_built", 0)) == tabs.size(), "the original BM shop category tabs are built (%d)" % tabs.size())
	check(tabs.map(func(t: Dictionary) -> int: return int(t.id)).has(5) and tabs.map(func(t: Dictionary) -> int: return int(t.id)).has(31), "카드&장비 and 마일리지 categories are tabs")
	await draw_offer(world, ctl, window)
	# Card drag scrolls the horizontal list.
	var content: Node2D = window.get("_content")
	var before_x: float = content.position.x
	var start: Vector2 = button_point(first_button(content))
	await drag(start, start + Vector2(-400, 0))
	evidence["shop_drag"] = {"before": before_x, "after": window.get("_content").position.x}
	if int(status.get("cards", 0)) > 6: check(window.get("_content").position.x < before_x - 50.0, "dragging a product card scrolls the list")
	check(not window.calculator.is_open(), "the drag does not open a purchase")
	# Tap another tab: its products replace the list.
	var tab_content: Node2D = window.get("_tab_content")
	if check(is_instance_valid(tab_content) and tab_content.get_child_count() == tabs.size(), "one original tab button per category"):
		var target_tab: int = -1
		for at: int in range(1, tabs.size()):
			for id: int in tabs[at].products:
				if world.source_shop.quote(id, 1).get("ok", false) or str(world.source_shop.quote(id, 1).get("reason", "")).contains("부족"): target_tab = at; break
			if target_tab >= 0: break
		if target_tab < 0: target_tab = 1
		var tab_button: Variant = first_button(window.get("_tab_content").get_child(target_tab), true)
		var tab_point: Vector2 = button_point(tab_button)
		evidence["tab_hit"] = hit_report(ctl, tab_point, tab_button)
		await tap(tab_point)
		for frame: int in 3: await process_frame
		evidence["tab_tap"] = {"point": str(tab_point), "tab": window.tab, "target": target_tab, "result": window.get("last_result")}
		check(window.tab == target_tab and int(window.get("last_result").get("cards", -1)) == tabs[target_tab].products.size(), "tapping a tab lists that category (%s)" % str(tabs[target_tab].name))
	# Buy one offer paid in a game currency.
	var offer: int = -1
	var quote: Dictionary = {}
	var offer_tab: int = -1
	for at: int in tabs.size():
		for id: int in tabs[at].products:
			var q: Dictionary = world.source_shop.quote(id, 1)
			if not q.get("ok", false) and str(q.get("reason", "")) == "구매 재화가 부족합니다":
				# Fund the price in its own game currency (its first original source).
				var price: Dictionary = world.source_shop.catalog.payment_quote(id, 1)
				var sources: Array = world.source_shop.catalog.currency(int(price.class_id)).get("sources", []) if int(price.get("unit_id", 0)) == 201 else [{"UnitID": int(price.unit_id), "ClassID": int(price.class_id)}]
				var saved_gold: int = int(world.gold)
				var saved_bag: Dictionary = world.inventory.duplicate(true)
				for source: Dictionary in sources:
					var resolved: Dictionary = world.source_shop.call("_resolve", world.source_shop.call("_token", int(source.UnitID), int(source.ClassID), int(price.total)), false, world.inventory, int(world.gold))
					if not resolved.get("ok", false): continue
					if resolved.binding.get("gold", false): world.gold = int(price.total) * 10
					else: world.inventory[str(resolved.binding.name)] = int(price.total) * 10
					evidence["cash_funding"] = {"currency": str(resolved.binding.get("name", "adena")), "amount": int(price.total) * 10}
					break
				q = world.source_shop.quote(id, 1)
				if not q.get("ok", false):
					world.gold = saved_gold
					world.inventory = saved_bag
			if q.get("ok", false) and int(q.get("payment", {}).get("unit_id", 37)) != 37:
				offer = id; quote = q; offer_tab = at
				break
		if offer >= 0: break
	if not check(offer >= 0, "a 유료 상점 offer is sold for game currency"): return
	window.select_tab(offer_tab)
	for frame: int in 2: await process_frame
	quote = world.source_shop.quote(offer, 1)
	evidence["cash_offer"] = {"id": offer, "quote_ok": quote.get("ok", false), "reason": quote.get("reason", ""), "payment": quote.get("payment", {}), "currency": quote.get("payment_binding", {}).get("name", "")}
	if not check(quote.get("ok", false), "the chosen offer can be paid: " + str(quote.get("reason", ""))): return
	var binding: Dictionary = quote.payment_binding
	check(int(quote.payment.unit_id) != 37, "the payment is a game currency, never a store payment")
	var wallet_before: int = int(world.gold) if binding.get("gold", false) else int(world.inventory.get(str(binding.name), 0))
	var bag_before: Dictionary = world.inventory.duplicate(true)
	# Tap the offer's card (scrolled into view) like a finger.
	var products: Array = window.call("_products")
	var at_card: int = -1
	for at: int in products.size():
		if int(products[at].id) == offer: at_card = at
	window.set("_scroll", -SHOP_WINDOW.COLUMN_WIDTH * float(floori(at_card / 2.0)))
	window.refresh()
	for frame: int in 3: await process_frame
	# The list is virtual: the built card of that product (scrolled into view).
	var built: Dictionary = window.get("_cards")
	var card_button: Variant = routable_button(built[at_card]) if built.has(at_card) else null
	var card_point: Vector2 = button_point(card_button)
	evidence["card_hit"] = hit_report(ctl, card_point, card_button)
	await tap(card_point)
	for frame: int in 2: await process_frame
	evidence["cash_keypad"] = {"card": at_card, "keypad": window.calculator.last_result}
	check(window.calculator.is_open(), "tapping a card opens the original quantity keypad")
	if not window.calculator.is_open(): return
	await tap(keypad_point(window.calculator, "Btn_Select"))
	check(await confirm_sale(self, hud), "the purchase is asked once more")
	for frame: int in 5: await process_frame
	var bought: Dictionary = window.get("last_purchase")
	var wallet_after: int = int(world.gold) if binding.get("gold", false) else int(world.inventory.get(str(binding.name), 0))
	var gained: Dictionary = {}
	for key: Variant in world.inventory:
		if int(world.inventory[key]) > int(bag_before.get(key, 0)) and str(key) != str(binding.get("name", "")): gained[key] = int(world.inventory[key]) - int(bag_before.get(key, 0))
	evidence["cash_purchase"] = {"result": bought.duplicate(true), "wallet": [wallet_before, wallet_after], "gained": gained}
	check(bought.get("ok", false), "확 인 buys the offer: " + str(bought.get("reason", "")))
	check(wallet_after == wallet_before - int(quote.payment.amount), "the game currency price is paid")
	check(bought.get("delivered", false) and not gained.is_empty(), "the offer's goods are in the bag")
	window.close()
	hud.call("_close_workspace")
	for frame: int in 3: await process_frame


# Run --store-only --multi-cart on a disposable installed profile. Repeat
# with --check-store-reload on that same profile in a new process.
func cart_digit(window: Object, index: int, digit: int) -> bool:
	await tap(button_point(window._list.content.get_child(index).source_nodes[4444]))
	if not check(window.calculator.is_open(),"open product "+str(index)):return false
	await tap(keypad_point(window.calculator,"Nd_Keypad/Btn_No_"+str(digit)))
	await tap(keypad_point(window.calculator,"Btn_Select"))
	return check(not window.calculator.is_open(),"edit product "+str(index))

func cart_case(world: Node,window: Object,goods: Array,path: String) -> void:
	var runtime: Object=world.source_shop
	var a: int=goods[0].id
	var b: int=goods[1].id
	var first: Dictionary=runtime.quote_merchant(a,1)
	var second: Dictionary=runtime.quote_merchant(b,1)
	var gold: int=world.gold
	var stock: Dictionary=world.inventory.duplicate(true)
	var ledger: Dictionary=runtime.export_state()
	world._finish_background_save(true)
	var digest: String=FileAccess.get_sha256(world.save_path())
	if not await cart_digit(window,0,3) or not await cart_digit(window,1,2):return
	if not check(window.order.lines.size()==2,"two separate cart entries"):return
	var cart: Dictionary=window.order.scene.project_player([66852]).player.source_nodes
	var cost: int=3*int(goods[0].price)+2*int(goods[1].price)
	check(cart[220].get_meta("source_text").source_lines[0].begins_with(window.price_text(cost)),"combined bill")
	var raw: Dictionary=window.order.pending.raw
	var weight: int=int(raw.current)+3*int(window.order.lines[a].raw.net)+2*int(raw.net)
	check(cart[968].get_meta("source_text").source_lines[0]=="%.3f%%" % (floorf(100000.0*weight/int(raw.capacity)+0.000000001)/1000.0),"combined weight")
	await tap(button_point(window.weight_max.scene.source_nodes[45872]))
	var expected: Dictionary=raw.duplicate()
	expected.current+=3*int(window.order.lines[a].raw.net)
	var lots: int=RUNTIME.weight_lots(expected,499)
	check(window.order.lines[b].count==lots and window.order.lines[a].count==3,"MAX reserves first product")
	await tap(button_point(window.weight_max.scene.source_nodes[47232]))
	if not await cart_digit(window,1,4):return
	check(window.order.lines[b].count==4 and window.order.lines[b].target==0 and window.order.lines.size()==2,"normal replaces MAX on second product")
	await tap(button_point(routable_button(window.order._slot)))
	if not check(window.calculator.is_open(),"first cart slot reopens"):return
	await tap(keypad_point(window.calculator,"Nd_Keypad/Btn_No_0"))
	await tap(keypad_point(window.calculator,"Btn_Cancel"))
	check(window.order.lines.size()==2 and window.order.lines[a].count==3,"cancel zero retains both")
	await tap(button_point(routable_button(window.order._slot)))
	await tap(keypad_point(window.calculator,"Nd_Keypad/Btn_No_0"))
	await tap(keypad_point(window.calculator,"Btn_Select"))
	if not check(window.order.lines.keys()==[b] and window.order.lines[b].count==4,"zero removes only first"):return
	if not await cart_digit(window,1,0):return
	check(window.order.lines.is_empty() and world.inventory==stock and world.gold==gold,"empty cart cancels payment")
	var refusals: Dictionary={}
	for fault: String in ["balance","weight","slot","stack","rule","write","success"]:
		if not await cart_digit(window,0,3) or not await cart_digit(window,1,2):return
		if not check(window.order.lines.size()==2,"pair ready "+fault):return
		var policies: Dictionary=runtime.merchant_prices.duplicate(true)
		var writer: Array=[]
		match fault:
			"balance":world.gold=cost-1
			"weight":world.inventory["QA heavy"]=world._carrying_capacity()
			"slot":
				for i: int in world._merchant_free_slots():world.inventory["[원본 보상] QA "+str(i)]=1
			"stack":world.inventory[second.name]=int(second.source_reference.item.get("MaxStackAmount",999999))
			"rule":runtime.merchant_prices[str(b)]={"goods_sha256":"stale"}
			"write":
				world.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:
					writer.append(true)
					return ERR_CANT_CREATE
		var before: Dictionary=world.inventory.duplicate(true)
		var coins: int=world.gold
		var point: Vector2=button_point(window.order.scene.source_nodes[35228])
		await tap(point)
		await tap(point)
		var result: Dictionary=window.last_purchase
		if fault=="success":
			if not check(result.get("ok",false) and result.get("order_ids",[]).size()==2,"two paid orders "+str(result)):return
			check(world.gold==gold-cost and runtime.state.revision==int(ledger.revision)+1,"double tap settles once")
			check(int(world.inventory.get(first.name,0))==int(stock.get(first.name,0))+3 and int(world.inventory.get(second.name,0))==int(stock.get(second.name,0))+2,"both goods delivered exactly once")
			if window.npc_name.contains("잡화상인"):
				check(window.goods().all(func(o: Dictionary)->bool:return not o.has("owned_count")),"general shelf omits owned amounts after payment")
			else:
				check(window.goods()[0].owned_count==world.inventory[first.name] and window.goods()[1].owned_count==world.inventory[second.name],"both original listing amounts refreshed")
			check(runtime.orders().is_empty() and window.order.lines.is_empty(),"nothing pending after settlement")
			if not await cart_digit(window,0,3) or not await cart_digit(window,1,2):return
			var active: Dictionary=window.order.pending
			var max_count: int=RUNTIME.weight_lots(active.limits,829)
			var held: int=world.inventory[second.name]
			var funds: int=world.gold
			await tap(button_point(window.weight_max.scene.source_nodes[44512]))
			if not check(max_count>0 and window.order.pending.count==max_count and window.order.pending.target==829,"MAX 82.9 on a second cart"):return
			await tap(button_point(window.order.scene.source_nodes[35228]))
			check(window.last_purchase.get("ok",false) and world.gold==funds-3*int(goods[0].price)-max_count*int(goods[1].price) and world.inventory[second.name]==held+max_count and world.inventory[first.name]==int(stock.get(first.name,0))+6,"combined MAX settles against both displayed products")
			check(window._tab=="all" and not window.sell_list.shown(),"the bag stays open beside the goods after both checkouts")
			evidence["max_cart"]=[max_count,world.gold,world.inventory[first.name],world.inventory[second.name]]
			var record:=FileAccess.open(path,FileAccess.WRITE)
			record.store_string(JSON.stringify({"key":first.name,"count":world.inventory[first.name],"gold":world.gold,"second":second.name,"other_count":world.inventory[second.name],"revision":runtime.state.revision}))
			record.close()
			evidence["multi_cart"]=[cost,lots,refusals,window.line_stats.lookups]
			return
		refusals[fault]=result.get("reason","")
		if fault=="stack":check("스택" in str(refusals[fault]),"second stack itself blocks delivery")
		if fault=="rule":check("판매행" in str(refusals[fault]),"second product eligibility rechecked")
		check(window._tab=="all" and not window.sell_list.shown(),"the bag stays open beside the goods "+fault)
		check(not result.get("ok",true) and world.inventory==before and world.gold==coins and runtime.export_state()==ledger and FileAccess.get_sha256(world.save_path())==digest,"no partial purchase "+fault+" "+str(result))
		if fault=="write":
			# The file is byte for byte the same (checked above): a refusal, not an
			# uncertain write. save_refusal_recovers_main_test keeps the lock's case.
			check(writer.size()==1 and not runtime.save_blocked,"failed writer invoked once and the shop goes on")
			world.equipment_collections.test_save_writer=Callable()
		world.inventory=stock.duplicate(true)
		world.gold=gold
		runtime.merchant_prices=policies


func cart_pages(world: Node, window: Object, point: Vector2) -> void:
	var gold: int=world.gold
	var stock: Dictionary=world.inventory.duplicate(true)
	var state: Dictionary=world.source_shop.export_state()
	for index: int in 6:
		if index==4:
			var start: Vector2=button_point(window._list.content.get_child(2).source_nodes[4444])
			await drag(start,start+Vector2(0,-195))
		if not await cart_digit(window,index,1):return
	if not check(window.order.lines.size()==6 and window.order.page==1,"sixth item in next original SlotSet"):return
	for direction: int in [1,-1]:
		var button: Vector2=button_point(routable_button(window.order._slot))
		await drag(button,button+Vector2(125*direction,0))
		if not check(window.order.page==(0 if direction==1 else 1) and not window.calculator.is_open(),"swipe cart without editing "+str(direction)):return
	var sale: Node2D=window.order.scene.project_player([66288]).player
	await tap(button_point(sale.source_nodes[5156]))
	if not check(window.order.lines.size()==6 and window.order.tab=="equip","retain cart while filtering"):return
	await tap(button_point(routable_button(window.order._slot)))
	if not check(window.calculator.is_open() and window.calculator._purchase.class_id==335,"cart edits original product by ID after filter"):return
	await tap(keypad_point(window.calculator,"Btn_Cancel"))
	var close: Dictionary=STORE_WINDOW.NamedTree.locate(window._scene,window.node_keys(),"Nd_TopMenu/Btn_Close")
	if not check(close.ok,"original store close"):return
	await tap(button_point(close.player.source_nodes[close.offset]))
	check(not window.is_open() and world.gold==gold and world.inventory==stock and world.source_shop.export_state()==state,"cancel all six by closing window")
	await tap(point)
	for frame: int in 5:await process_frame
	check(window.is_open() and window.order.lines.is_empty() and window.line_stats.lookups==0,"reopen merchant with no cart or sale rows")
	window.close()
	world.hud.call("_close_workspace")
