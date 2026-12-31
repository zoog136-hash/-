extends SceneTree
## NPC shop rules read from the original 523 tables (audit PR #1539, the shop
## rows of "드랍·화폐·상점·교환"):
## 1. Time-limited goods (MerchantGoods.LimitStartTime/LimitEndTime ->
##    DateTimes_Korean): refused with the original date ("판매 기간이 종료된
##    상품입니다 (종료 YYYY-MM-DD)"), never sold; LimitStartHour/LimitEndHour and
##    an unresolved ID keep "NPC 원본 시간 조건 해석 필요".
## 2. Blessed/cursed goods (MerchantGoods.ItemBlessCodeID 2/3) are issued by
##    the shared 523 supplier with the row's own bless code; a code ItemBlessCode
##    does not name Normal/Blessed/Cursed (0 "Invalid", 14 "Lost") is 미해석.
## 3. No item-name keyword ("기간"/"삭제"/"이벤트") refuses goods; the original
##    data does (ItemClass.TestItem, removed_items523/RETIRED_ITEMS, the 523
##    supplier's lifetime).
## 4. A sale is priced only by the original BuyList (MerchantGoods
##    DialogActionTypeID 2, ItemClass.Cost × Percentage / 100); an item it does
##    not list is not bought, automatic selling included.
## Without the pack the rule pieces run on fixtures (PRESENCE.partial).
##   godot --headless --path <repo> --script res://tests/shop_original_rules523_main_test.gd -- --source523-pack=<pack>
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const SUPPLY := preload("res://scripts/loot/patch523_item_inventory.gd")
const ENDED: String = "판매 기간이 종료된 상품입니다 (종료 "
const NOT_STARTED: String = "판매 시작 전 상품입니다 (시작 "
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node
var pack_mode: bool = false

class FixtureRuntime:
	extends "res://scripts/shop/source523_shop_runtime.gd"
	var dates: Dictionary = {}
	var clock: int = 0
	func _limit_date(id: int) -> Dictionary:
		return dates.get(id, {})
	func _now() -> int:
		return clock

class NoShopHost:
	extends Node
	var gold: int=200
	var patch523_owner_state_problem: String=""
	var inventory: Dictionary = {"HP 물약":5}
	var item_instances: Dictionary = {}
	var equipped_items: Dictionary = {}
	var loot_catalog: Dictionary = {"by_name":{"HP 물약":{"name":"HP 물약","slot":"consumable","grade":"일반"}}}
	func _find_catalog_item_record(name: String) -> Dictionary: return loot_catalog.by_name.get(name,{})

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_ORIGINAL_RULES523_FAIL: ", label)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func _initialize() -> void: run.call_deferred()

func run() -> void:
	synthetic()
	root.size = Vector2i(1280,720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var runtime: Variant = world.get("source_shop")
		pack_mode = PRESENCE.definitions() and runtime != null and runtime.catalog != null and runtime.catalog.available() and runtime.npc_definitions.problem.is_empty()
		evidence["pack_mode"] = pack_mode
		if pack_mode: pack_route(runtime)
		weight_main()
	print("SHOP_ORIGINAL_RULES523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, pack_mode, "523 MerchantGoods rows on actual Main")))
	world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func weight_main() -> void:
	var old: Dictionary=world.inventory
	var previous: String=world.equipped_ammo
	var index: Dictionary=world.item_weight_index
	var saved_index: Dictionary=index.duplicate()
	var builds: int=world.item_weight_index_builds
	var proof:=preload("res://scripts/loot/carried_weight523.gd").new()
	var by_name: Dictionary={"light":{"points":1,"source_weight_raw":1},"other":{"points":1,"source_weight_raw":1},"potion":{"points":3,"source_weight_raw":351},"free":{"points":0,"source_weight_raw":0}}
	proof.reset(world._item_weight_rules().source_weight_policy,by_name)
	var coarse: Dictionary={"light":1,"other":1,"potion":3,"free":0}
	check(proof.total({"light":100,"free":100000},coarse)==200,"hundred hundredths, no type default on weight zero")
	check(proof.total({"light":23,"other":77},coarse)==200 and proof.total({"potion":100},coarse)==351*200,"split stacks and 351 hundredths")
	check(proof.unit("light",{"light":7})==1400,"a changed host alias keeps its override")
	for boundary: int in [498,499,500,828,829,830,999,1000,1001]:
		var exact: int=proof.total({"light":boundary},coarse)
		var projected: Dictionary={"net":2,"current":exact,"maximum":maxi(0,1000-boundary),"capacity":2000}
		for target: int in [499,829]:
			check(RUNTIME.weight_lots(projected,target)==maxi(0,target-boundary),"last whole lot "+str([boundary,target]))
		check(exact==2*boundary and proof.box_refusal({"light":boundary},coarse,10,1).is_empty(),"box weight is counted but does not cap opening "+str(boundary))
	if pack_mode:verify_source_units()
	elif "--verify-bag-units" in OS.get_cmdline_user_args():check(false,"requested original 523 units require a prepared pack")

	var key: String="fixture arrow · 원본#337"
	var bullet: String="fixture bullet · 원본#75174"
	var old_policy: RefCounted=world.carried_weight
	world.carried_weight=preload("res://scripts/loot/carried_weight523.gd").new()
	world.carried_weight.reset(world._item_weight_rules().source_weight_policy)
	world.carried_weight.register({"name":key,"source_item_class_id":337,"source_weight":1})
	world.carried_weight.register({"name":bullet,"source_item_class_id":75174,"source_weight_raw":351})
	world.carried_weight.register({"name":"odd","source_item_class_id":477,"source_m_native_item":true,"source_weight":100})
	world.carried_weight.register({"name":"empty","source_item_class_id":478,"source_weight":0})
	world.carried_weight.register({"name":"cached","source_item_class_id":389})
	index["cached"]=1
	check(world.carried_weight.unit("cached",index)*2==world.carried_weight.scale and world.carried_weight.unit("odd · 축복",index)*2==world.carried_weight.scale,"one point halved in both cached and source variants")
	check(world.carried_weight.unit("empty",index)==0 and world.carried_weight.total({"odd":3,"odd · 저주":3},index)==3*world.carried_weight.scale,"zero and two odd lots are exact")
	var half_units: int=2*int(world._carrying_capacity())
	check(half_units>0 and world.carried_weight.total({"odd":half_units},index)==world._carrying_capacity()*world.carried_weight.scale,"box reward fits exactly at two arrows per point")
	check(world.carried_weight.total({"odd":half_units+1},index)*2==(half_units+1)*world.carried_weight.scale and world.carried_weight.box_refusal({"odd":half_units+1},index,world._carrying_capacity(),1).is_empty(),"one extra half point is allowed only for owned boxes")
	index[key]=1
	index[bullet]=3
	index["fixture regular"]=7
	world.inventory={key:1,bullet:1,"fixture regular":1}
	var units: int=world._inventory_weight_units()
	var scale: int=world.carried_weight.scale
	check(scale==200 and units==7*scale+352 and world._inventory_total_weight()==9,"one odd raw unit + legacy bullet + unchanged regular")
	world.equipped_ammo=key
	check(world._inventory_weight_units()==units,"equipping does not remove ammunition weight")
	world.inventory[key]=20000
	var bag: Object=world.hud.lineage_inventory_ui
	var owned: Dictionary=bag.character_state
	var before: String=bag.capacity_label.text
	var dr: Dictionary=JSON.parse_string(JSON.stringify(world.inventory))
	world.inventory=dr
	check(world._inventory_weight_units()==100*scale+7*scale+351 and world._inventory_total_weight()==109,"large ammo stack rounds only after aggregation across JSON restore")
	bag.character_state={"carried_points":float(world._inventory_weight_units())/scale,"current_weight":109,"max_weight":200}
	bag.capacity_label.text="3 / 312"
	bag._refresh_weight()
	check(bag.weight_readout.text.contains("108.755") and bag.capacity_label.text=="54% · 3 / 312","Main bag fractional points, percentage and slot count")
	check(world.item_weight_index_builds==builds and index[key]==1 and index[bullet]==3,"integer startup index retained")
	for step: int in [498,499,500,828,829,830,1000]:
		bag.character_state={"carried_points":step/10.0,"max_weight":100}
		bag._refresh_weight()
		check(bag.capacity_label.text==str(floori(step/10.0))+"% · 3 / 312","Main bag weight threshold "+str(step))
	var auto=world.inventory_automation.maintenance
	var occupied: int=auto.schedule_occupied_slots()
	var old_revision: int=auto._bag_revision
	for tick: int in range(60):
		if auto.schedule_occupied_slots()!=occupied:check(false,"idle schedule slot reuse")
	check(auto._bag_revision==old_revision and auto._bag_slots==auto._occupied_slots(),"unchanged AUTO observation retained")
	world.inventory[key]-=1
	world.mark_ownership_changed()
	auto.schedule_occupied_slots()
	check(auto._bag_revision>old_revision and auto._bag_slots==auto._occupied_slots(),"same-size debit invalidates AUTO observation")
	var original_shop: RefCounted=world.source_shop
	var previous_gold: int=world.gold
	var fixture:=GoodsRuntime.new()
	fixture.world=world
	fixture.catalog=GoodsCatalog.new()
	fixture.npc_definitions=GoodsDefinitions.new()
	fixture.clock=int(Time.get_unix_time_from_datetime_string("2026-12-10T19:59:59"))
	world.gold=10000
	world.source_shop=fixture
	var window:=preload("res://scripts/ui/original_ui/source_main_store_window.gd").new()
	var keypad:=Keypad.new()
	keypad._pack=RefCounted.new()
	keypad._tree=KeypadScene.new()
	window.calculator=keypad
	window._hud=weakref(world.hud)
	window._parent=weakref(world)
	window._goods=[{"id":7}]
	var opened: Dictionary=window._buy_requested(0,true)
	check(opened.get("by_weight",false) and keypad.is_open(),"Main NPC weight keypad opens on fixture row")
	if keypad.is_open():
		keypad.press_digit(9)
		check(keypad.selected_lots()==1,"weight 9 buys one three-item bundle")
		world.gold=0
		keypad.select()
		check(not window.last_purchase.get("ok",true) and world.gold==0 and not world.inventory.has("책 · 원본#177192"),"Main rechecks balance on confirmation")
	world.gold=10000
	fixture.capacity=0
	touch_source(world,Callable(window,"_buy_requested").bind(0,true))
	if check(keypad.is_open(),"Main calculator touch"):
		touch_source(world,keypad._tree.spec["Nd_Keypad/Btn_Max"].activate)
		touch_source(world,keypad._tree.spec["Nd_Keypad/Btn_Max"].activate)
		if check(keypad.target_permille==829 and keypad.selected_lots()>0,"Main second preset"):
			touch_source(world,keypad._tree.spec.Btn_Select.activate)
			if check(keypad._tree.spec.has("Btn_Yes"),"Main preview"):
				world.gold=0
				touch_source(world,keypad._tree.spec.Btn_Yes.activate)
				check(not window.last_purchase.ok and world.gold==0 and not world.inventory.has("책 · 원본#177192"),"Main stale preview refused before debit")
	keypad.close()
	world.source_shop=original_shop
	world.gold=previous_gold
	bag.character_state=owned
	bag.capacity_label.text=before
	bag._refresh_weight()
	world.inventory=old
	world.carried_weight=old_policy
	world.equipped_ammo=previous
	index.clear()
	index.merge(saved_index)

## --- Rule pieces (no pack) -----------------------------------------------------

class ShelfCatalog:
	extends RefCounted
	func available() -> bool:return true

## Isolate the real order and inventory validation cost from catalog lookup.
class ShelfRuntime:
	extends FixtureRuntime
	var validations: int=0
	var clock_checks: int=0
	func _check_action_state(internal: bool, preview_only: bool=false) -> Dictionary:
		validations+=1
		return super._check_action_state(internal,preview_only)
	func _now() -> int:
		clock_checks+=1
		return clock
	func _quote_merchant_ready(id: int, quantity: int, _preview_only: bool=false, _listed: Dictionary={}) -> Dictionary:
		if id%2==0:return fail("insufficient funds")
		return {"ok":true,"payment":{"unit_id":4,"class_id":26,"amount":id*quantity},"goods":[id]}

func listing_validation() -> void:
	var host:=NoShopHost.new()
	var shop:=ShelfRuntime.new()
	shop.world=host
	shop.catalog=ShelfCatalog.new()
	shop.clock=100
	shop.state.clock_highwater=99
	var token: Dictionary={"unit_id":4,"class_id":26,"amount":1}
	var ids: Array[int]=[]
	for id: int in range(1,65):
		ids.append(id)
		host.inventory[str(id)]=id
		shop.state.orders[str(id)]={"status":"claimed","kind":"merchant","offer_id":id,"quantity":1,"paid_at":1,"claimed_at":2,"pack_sha256":"a".repeat(64),"goods":[token],"payment":token}
	shop.state.next_order=65
	var saved: PackedByteArray=var_to_bytes([shop.state,host.inventory])
	var expected: Dictionary={}
	var start: int=Time.get_ticks_usec()
	for id: int in ids:
		var quote: Dictionary=shop.quote_merchant(id)
		expected[id]={"ok":true,"payment":quote.payment} if quote.ok else {"ok":false,"reason":quote.reason}
	var single_us: int=Time.get_ticks_usec()-start
	check(shop.validations==64 and shop.clock_checks==64 and expected[1].ok and not expected[2].ok,"individual quotes check each action")
	shop.validations=0
	shop.clock_checks=0
	start=Time.get_ticks_usec()
	var listed: Dictionary=shop.merchant_listing(ids)
	var batch_us: int=Time.get_ticks_usec()-start
	print("SHOP_LIST_BENCH ",JSON.stringify({"orders":64,"rows":ids.size(),"individual_us":single_us,"batch_us":batch_us}))
	check(listed==expected and shop.validations==1 and shop.clock_checks==64,"one history validation, all clocks and displayed outcomes preserved")
	check(saved==var_to_bytes([shop.state,host.inventory]),"listing leaves order and inventory bytes intact")
	shop.clock=98
	check(not shop.merchant_listing(ids)[1].ok,"clock rollback still blocks")
	shop.clock=100
	shop.state.orders["64"].quantity=0
	check(not shop.merchant_listing(ids)[1].ok and not shop.buy_merchant(1).ok,"corruption after listing blocks both refresh and purchase")
	shop.state.orders["64"].quantity=1
	host.inventory["1"]=-1
	check(not shop.merchant_listing(ids)[1].ok,"invalid inventory blocks listing")
	host.inventory["1"]=1
	check(shop.merchant_listing(ids)==expected,"next refresh reads repaired state")
	host.free()

## Exercise the real quote, keypad, purchase, grant and reload with synthetic
## rows, an in-memory save and no original resource dependency.
class GoodsCatalog:
	extends ShelfCatalog
	var loaded_sha256: String="c".repeat(64)
	var model_input_identity: Dictionary={}
	var row: Dictionary={"MerchantsID":10,"MerchantGoodGUID":901,"ItemClassID":177192,
		"DialogActionTypeID":1,"ItemBlessCodeID":1,"AvailableSiegeTime":true,
		"LimitNotInSiegeTime":false,"LimitMinLevel":0,"LimitMaxLevel":0,
		"LimitCount":9,"LimitServerCount":5,"LimitCountPerAccount":false,
		"LimitCountRefreshTypeID":1,"Amount":3}
	func merchant_offer(_id: int) -> Dictionary:return {"goods":row,"item":{}}
	func item_identity(_id: int) -> Dictionary:return {}
	func record(_table: String,id: int) -> Dictionary:return {"ID":id,"Name":"Book","TestItem":false}

class GoodsDefinitions:
	extends RefCounted
	var loaded_sha256: String=""
	var input_identity: Dictionary={}
	var source_semantics: Dictionary={}
	var rules: Dictionary={"zero_hours_are_open":true,"zero_dates_are_open":true}
	func context(_merchant: int,_id: int,_host: Object) -> Dictionary:
		return {"ok":true,"rules_sha256":"a".repeat(64),"label":"test","origin":"test","npc_pack_sha256":"b".repeat(64)}

class GoodsRuntime:
	extends FixtureRuntime
	var capacity: int=15
	var use_native: bool=false
	var physical: bool=false
	var lookups: Array[int]=[]
	func _native_supply_binding(_item_class_id: int,bless: int) -> Dictionary:
		lookups.append(bless)
		return {"name":"book-%d" % bless,"record":{},"native_supply":true,"native_equipment":physical}
	var unit_price: int=10
	func merchant_price(_id: int) -> Dictionary:
		return {"ok":true,"amount":unit_price,"unit_id":4,"class_id":26,"origin":"test"}
	func _resolve(_token_data: Dictionary,giving: bool,_inventory: Dictionary,_gold: int,preview_only: bool=false) -> Dictionary:
		if not giving:return {"ok":true,"binding":{"gold":true}}
		if use_native:return super._resolve(_token_data,giving,_inventory,_gold,preview_only)
		return {"ok":true,"binding":{"name":"책 · 원본#177192","record":{"source_max_stack":capacity}}}

class Buyer:
	extends NoShopHost
	var hud: Node
	var scans: int=0
	var level: int=50
	var source_shop: RefCounted
	var pending_map_save_record: Dictionary={}
	var item_weight_index: Dictionary={}
	var next_item_instance_id: int=1
	var saved_json: String=""
	func _save_game(_force: bool,overrides: Dictionary={}) -> Error:
		saved_json=JSON.stringify(overrides)
		return OK
	func _update_hud(_by: String = "outside") -> void:pass
	func publish_bag_change_hud(by: String = "outside") -> void: _update_hud(by)
	var capacity_points: int=50000
	var free_slots: int=312
	var carried_weight=preload("res://scripts/loot/carried_weight523.gd").new()
	func _merchant_free_slots() -> int:
		scans+=1
		return free_slots
	func _carrying_capacity() -> int:return capacity_points
	func _enhancement_kind_for_record(_record: Dictionary) -> String:return ""

class BuyerHud:
	extends Node
	var character_state: Dictionary={}
	func show_message(_message: String) -> void:pass
	func refresh_inventory(_inventory: Dictionary) -> void:pass

class KeypadScene:
	extends RefCounted
	var spec: Dictionary
	func scene_of(_member: String,_spec: Dictionary,_out: Dictionary) -> Dictionary:
		spec=_spec
		return {"ok":true,"scene":Node2D.new()}

class Keypad:
	extends "res://scripts/ui/original_ui/source_main_calculator.gd"
	# Only the CSB and its text nodes are absent in the synthetic run.
	func _show() -> Dictionary:return {"ok":true,"value":value}

# Dispatch actual press/release through the original button class. The
# synthetic member supplies only the button rectangle and scene bindings.
func touch_source(parent: Node, action: Callable) -> void:
	var button:=preload("res://scripts/ui/original_ui/source_button.gd").new()
	parent.add_child(button)
	button.bind_activation(action,Vector2(60,40),true)
	var event:=InputEventScreenTouch.new()
	event.position=button._input_area.get_global_transform_with_canvas()*Vector2(30,20)
	event.index=1
	event.pressed=true
	check(button.handle_native_touch(event,event.position).handled,"press captured")
	event.pressed=false
	check(button.handle_native_touch(event,event.position).activated,"release activated")
	button.free()

# Exercise the same layout projection, renderer and touch router even when
# no private map or UI pack is installed. No pixels in the fixture. With
# STORE_UI_ROOT and STORE_UI_SHA, use that pinned UI52 for the faces.
class LayoutPack:
	extends RefCounted
	var manifest_sha256: String="a".repeat(64)
	var manifest: Dictionary={"files":{"UI/Store/Store_All.csb":{"sha256":"b".repeat(64)}}}
	var reads: int=0
	func widget(label: String, x: int) -> Dictionary:
		return {"name":label,"visible":false,"size":[70,40],"position":[x,0],"scale":[1,1],
			"anchorPoint":[0,0],"rotationSkew":[0,0],"color":[255,255,255,255],
			"touchEnabled":false,"zOrder":0,"alpha":255,"actionTag":0}
	func layout_source(_member: String) -> Dictionary:
		reads+=1
		var faces: Array=[]
		var names: Dictionary={45872:"Btn_Max49_OFF",47232:"Btn_Max49_ON",44512:"Btn_Max82_OFF",43152:"Btn_Max82_ON"}
		for offset: int in names:
			var options: Dictionary={"widgetOptions":widget(names[offset],-140 if offset in [45872,47232] else 0),
				"normalData":{"path":""},"pressedData":{"path":""},"disabledData":{"path":""},"displaystate":true,"text":""}
			faces.append({"classname":"Button","_offset":offset,"options":options,"children":[]})
		var group: Dictionary={"classname":"SingleNode","_offset":43088,"options":widget("Nd_Max",0),"children":faces}
		var base: Dictionary=widget("Store_All",0)
		base.visible=true
		return {"_source_sha256":"b".repeat(64),"nodeTree":{"classname":"Node","_offset":1,"options":base,
			"children":[group,{"classname":"Unsupported","_offset":48736,"children":[]}]}}
	func scene(_member: String) -> Dictionary:return {}

func max_touch(window: RefCounted, offset: int, expected: int) -> void:
	var nodes: Dictionary=window.weight_max.scene.source_nodes
	var candidates: Array=[]
	for key: int in [45872,47232,44512,43152]:candidates.append(nodes[key].get_meta("source_button"))
	var button: Node=nodes[offset].get_meta("source_button")
	var area: Control=button.get("_input_area")
	var event:=InputEventScreenTouch.new()
	event.position=area.get_global_transform_with_canvas()*(area.size*0.5)
	event.index=2
	event.pressed=true
	var router:=preload("res://scripts/ui/original_ui/source_button_router.gd").new()
	check(router.route(event,event.position,candidates).handled and router.captured_button(2)==button,"capture visible MAX "+str(offset))
	event.pressed=false
	check(router.route(event,event.position,candidates).activated and window.weight_max.target==expected,"release MAX "+str(offset))
	for key: int in [45872,47232,44512,43152]:
		var chosen: bool=expected==(499 if key in [45872,47232] else 829)
		check(nodes[key].is_visible_in_tree()==(chosen==(key in [47232,43152])),"MAX exclusive state "+str(key))

func percent_purchase() -> void:
	var host:=Buyer.new()
	root.add_child(host)
	var hud:=BuyerHud.new()
	host.add_child(hud)
	var shop:=GoodsRuntime.new()
	shop.world=host
	host.source_shop=shop
	shop.catalog=GoodsCatalog.new()
	shop.npc_definitions=GoodsDefinitions.new()
	shop.clock=int(Time.get_unix_time_from_datetime_string("2026-12-10T19:59:59"))
	shop.capacity=0
	var item: String="책 · 원본#177192"
	host.gold=100000
	host.capacity_points=1000
	host.item_weight_index={"extra":4}
	host.inventory={"책":100,item:5,"extra":1}
	var window:=preload("res://scripts/ui/original_ui/source_main_store_window.gd").new()
	var keypad:=Keypad.new()
	var tree:=KeypadScene.new()
	keypad._pack=RefCounted.new()
	keypad._tree=tree
	window.calculator=keypad
	window._hud=weakref(hud)
	window._parent=weakref(host)
	window._goods=[{"id":7}]
	var layout:=LayoutPack.new()
	layout.manifest.files[window.ROOT].sha256="c".repeat(64)
	check(not preload("res://scripts/ui/original_ui/source_store_max.gd").project(layout).ok,"foreign layout is not mounted")
	var source: RefCounted=LayoutPack.new()
	if not OS.get_environment("STORE_UI_ROOT").is_empty():
		source=preload("res://scripts/ui/original_ui/source_pack.gd").new()
		if not check(source.open(OS.get_environment("STORE_UI_ROOT"),OS.get_environment("STORE_UI_SHA")).ok,"open pinned Store_All UI"):
			host.free()
			return
	var stage:=Node2D.new()
	host.add_child(stage)
	var mounted: Dictionary=window.weight_max.mount(source,stage,Callable(window,"_max_requested"))
	if not check(mounted.ok,"Store_All MAX "+str(mounted)):
		host.free()
		return
	window.weight_max.scene.position=window.LAYOUT_POSITION
	check(not window.weight_max.scene.source_nodes.has(48736),"sale group stays out")
	max_touch(window,45872,499)
	max_touch(window,44512,829)
	max_touch(window,43152,0)
	max_touch(window,45872,499)
	window.weight_max.scene.free()
	window.weight_max.reset()
	mounted=window.weight_max.mount(source,stage,Callable(window,"_max_requested"))
	if not check(mounted.ok and window.weight_max.target==0,"reopen clears preset"):
		host.free()
		return
	window.weight_max.scene.position=window.LAYOUT_POSITION
	if source is LayoutPack:check(source.reads==1,"repeat uses projected layout")
	max_touch(window,45872,499)
	evidence["store_max"]={"installed":not source is LayoutPack,"faces":4,"repeat":true}
	var limits: Dictionary=shop.bag_limits(shop.quote_merchant(7))
	check(RUNTIME.weight_lots(limits,499)==20 and RUNTIME.weight_lots(limits,829)==56,"319 + 20x9 exactly 499, 319 + 56x9 = 823")
	limits.current+=1
	check(RUNTIME.weight_lots(limits,499)==19,"one scaled unit above threshold")
	limits.net=0
	check(RUNTIME.weight_lots(limits,829)==0,"no positive net weight")
	host.item_weight_index[item]=0
	window._buy_requested(0,true)
	check(not keypad.by_weight and keypad.press_max().value==10000,"weightless goods retain funded count MAX")
	keypad.cancel()
	host.item_weight_index.erase(item)
	max_touch(window,47232,0)
	# Only another price refuses the reviewed share. A smaller weight limit or a
	# heavier bag buys the lots that still fit; a changed wallet buys them all.
	var fits: Dictionary={"capacity":19,"stock":19,"balance":20,"price":0}
	var untouched: Dictionary=shop.export_state()
	for change: String in ["cancel","capacity","price","balance","stock","confirm"]:
		if change=="confirm":max_touch(window,45872,499)
		touch_source(host,Callable(window,"_buy_requested").bind(0,change!="confirm"))
		if not check(keypad.is_open() and keypad.volume_text().contains("49.9"),"percentage hint"):break
		if change!="confirm":touch_source(host,tree.spec["Nd_Keypad/Btn_Max"].activate)
		else:check(window._max_requested(829).get("ignored_under_keypad",false),"modal blocks preset changes")
		check(keypad.target_permille==499 and keypad.selected_lots()==20,"first preset selects complete lots")
		if change=="cancel":
			touch_source(host,tree.spec["Nd_Keypad/Btn_Max"].activate)
			check(keypad.target_permille==829 and keypad.selected_lots()==56,"second preset")
		touch_source(host,tree.spec.Btn_Select.activate)
		if not check(tree.spec.has("Btn_Yes") and host.saved_json.is_empty(),"review without payment"):break
		if change=="cancel":
			touch_source(host,tree.spec.Btn_Cancel.activate)
			check(host.gold==100000 and not keypad.is_open(),"cancel preserves balance")
			continue
		check(tree.spec.Text_Message.text.contains("49.9%") and tree.spec.Text_Message.text.contains("200 아데나") and tree.spec["Nd_Result/Nd_Slot/Label_Item"].text.contains("20묶음 (60개)"),"final weight, bill, lots and pieces")
		if change=="capacity":host.capacity_points=999
		if change=="price":shop.unit_price=11
		if change=="balance":host.gold+=1
		if change=="stock":host.inventory[item]+=1
		var accept: Callable=tree.spec.Btn_Yes.activate
		touch_source(host,accept)
		if change=="confirm":
			check(window.last_purchase.get("delivered",false) and host.gold==99800 and host.inventory[item]==65,"paid once")
			check(not accept.call().ok and host.gold==99800 and host.inventory[item]==65,"duplicate release rejected")
			var restored: Dictionary=JSON.parse_string(host.saved_json)
			check(shop.check_load(restored).is_empty() and restored.source_shop.orders["1"].quantity==20,"percentage purchase reloads")
		else:
			var lots: int=fits[change]
			check(window.last_purchase.ok==(lots>0) and host.saved_json.is_empty()==(lots==0) and host.gold==100000+int(change=="balance")-10*lots and host.inventory[item]==5+int(change=="stock")+3*lots,"changed "+change+" settles %d of 20 lots: %s" % [lots,window.last_purchase.get("reason","")])
			check(window.last_purchase.get("bought_less",false)==(lots==19),"fewer lots are told: "+change)
			host.saved_json=""
			shop.state=untouched.duplicate(true)
			host.capacity_points=1000
			shop.unit_price=10
			host.gold=100000
			host.inventory[item]=5
	host.free()

func general_purchase() -> void:
	var host:=Buyer.new()
	root.add_child(host)
	var hud:=BuyerHud.new()
	host.add_child(hud)
	host.hud=hud
	var shop:=GoodsRuntime.new()
	host.source_shop=shop
	shop.world=host
	shop.catalog=GoodsCatalog.new()
	shop.npc_definitions=GoodsDefinitions.new()
	shop.clock=int(Time.get_unix_time_from_datetime_string("2026-12-10T19:59:59"))
	var window:=preload("res://scripts/ui/original_ui/source_main_store_window.gd").new()
	var keypad:=Keypad.new()
	var tree:=KeypadScene.new()
	keypad._pack=RefCounted.new()
	keypad._tree=tree
	window.npc_name="[잡화상인] QA"
	window.calculator=keypad
	window._hud=weakref(hud)
	window._parent=weakref(host)
	window._goods=[{"id":7}]
	var ids: Array[int]=[7]
	var item: String="책 · 원본#177192"
	for already: int in [0,6,14]:
		host.inventory={} if already==0 else {item:already}
		host.gold=200
		host.scans=0
		hud.character_state={"carried_points":float(3*already)}
		var listed: Dictionary=shop.merchant_listing(ids,true)
		check(listed[7].ok and not listed[7].has("owned_count"),"manual listing never computes holdings")
		check(window._buy_requested(0).get("maximum",0)==5 and host.scans==0,"same offer before delivery, no slot traversal")
		touch_source(host,tree.spec["Nd_Keypad/Btn_No_2"].activate)
		touch_source(host,tree.spec.Btn_Select.activate)
		if already==14:
			check(not window.last_purchase.ok and host.inventory[item]==14 and host.gold==200,"delivery rejects insufficient stack space")
		else:
			check(window.last_purchase.ok and host.inventory[item]==already+6 and host.gold==180 and host.scans==1,"one live admission and one payment")
	host.free()

func merchant_quantity() -> void:
	var host:=Buyer.new()
	root.add_child(host)
	var hud:=BuyerHud.new()
	host.add_child(hud)
	var shop:=GoodsRuntime.new()
	var goods:=GoodsCatalog.new()
	shop.world=host
	host.source_shop=shop
	shop.catalog=goods
	shop.npc_definitions=GoodsDefinitions.new()
	shop.clock=int(Time.get_unix_time_from_datetime_string("2026-12-10T19:59:59"))
	shop.state.purchases["merchant:901"]=[{"at":shop.clock,"quantity":3}]
	host.inventory={"책":100,"책 · 원본#177192":5}
	var saved: PackedByteArray=var_to_bytes([shop.state,host.inventory,host.gold,goods.row])
	var window:=preload("res://scripts/ui/original_ui/source_main_store_window.gd").new()
	var keypad:=Keypad.new()
	keypad._pack=RefCounted.new()
	keypad._tree=KeypadScene.new()
	window.calculator=keypad
	window._hud=weakref(hud)
	window._parent=weakref(host)
	window._goods=[{"id":7}]
	var ids: Array[int]=[7]
	var listing: Dictionary=shop.merchant_listing(ids)
	check(listing[7].get("owned_count",-1)==5,"stock uses the issued key, not a matching display title")
	check(window._buy_requested(0).get("maximum",0)==3 and keypad.press_max().value==3,"old stock and purchase history do not restrict available space")
	keypad.cancel()
	var quote: Dictionary=shop.quote_merchant(7,2)
	check(quote.ok and quote.goods[0].amount==6 and quote.payment.amount==20 and shop.quote_merchant(7,3).ok,"purchase count and bundle size stay separate")
	check(saved==var_to_bytes([shop.state,host.inventory,host.gold,goods.row]),"display leaves original rows, save and bag unchanged")
	shop.clock+=1
	check(window._buy_requested(0).get("maximum",0)==3 and shop.quote_merchant(7,3).ok and not shop.quote_merchant(7,4).ok,"same three complete bundles across the former 05:00 KST reset")
	keypad.cancel()
	host.gold=19
	check(window._buy_requested(0).get("maximum",0)==1,"balance still caps quantity")
	keypad.cancel()
	host.gold=200
	host.inventory["책 · 원본#177192"]=13
	var full: Dictionary=shop.merchant_listing(ids)[7]
	check(not full.ok and full.get("owned_count",-1)==13 and not shop.buy_merchant(7,1).ok,"stack too full after selection, checkout still blocked")
	host.inventory["책 · 원본#177192"]=5
	shop.capacity=0
	goods.row.LimitCountPerAccount=true
	goods.row.LimitCount=4
	shop.merchant_prices["7"]={"refresh_unit":111}
	check(window._buy_requested(0).get("maximum",0)==20 and shop.quote_merchant(7,20).ok,"neither account nor server caps a funded purchase")
	keypad.cancel()
	host.gold=100000
	shop.state["npc_reset_rule_hashes"]={"merchant:901":"d".repeat(64)}
	# 105 owned × 3 points; three items per lot at 3 points each.
	host.capacity_points=334
	check(window._buy_requested(0,true).get("maximum",0)==2,"free weight limits complete bundles")
	check(keypad.by_weight and keypad.maximum==18 and keypad.value==0,"row calculator opens weight input")
	keypad.press_digit(8)
	check(keypad.selected_lots()==0 and keypad.select().get("refused","")=="count_zero","no partial lot")
	keypad.press_max()
	check(keypad.selected_lots()==2 and keypad.volume_text().contains("6개"),"weight to lots to units")
	host.capacity_points=323
	keypad.select()
	check(not window.last_purchase.ok and host.gold==100000 and host.inventory["책 · 원본#177192"]==5,"capacity changed after input")
	host.capacity_points=50000
	check(window._buy_requested(0).get("maximum",0)==5520 and keypad.press_max().value==5520,"weight and funds above former 1000 cutoff")
	for digit: int in [1,0,0,1]:keypad.press_digit(digit)
	check(keypad.select().get("selected",0)==1001 and window.last_purchase.get("delivered",false),"keypad confirmation pays and delivers 1001 bundles")
	check(host.gold==89990 and host.inventory["책 · 원본#177192"]==3008,"one debit and one stack grant")
	var restored: Dictionary=JSON.parse_string(host.saved_json)
	check(shop.check_load(restored).is_empty() and restored.source_shop.orders["1"].quantity==1001,"large NPC order survives JSON save validation")
	var invalid: Dictionary=restored.duplicate(true)
	invalid.source_shop.orders["1"].kind="market"
	check(not shop.check_load(invalid).is_empty(),"market orders retain their own batch limit")
	shop.accept_load(restored)
	check(shop.state.npc_reset_rule_hashes["merchant:901"]=="d".repeat(64) and shop.quote_merchant(7,1001).ok,"reload preserves old history without blocking new purchases")
	check(not shop.quote_merchant(7,0).ok and not shop.quote_merchant(7,-1).ok and not shop.quote_merchant(7,RUNTIME.LIMIT).ok,"invalid counts and unsafe products stay refused")
	check(not shop.buy_merchant(7,8999,RUNTIME.Delivery.BAG).ok and host.gold==89990 and host.inventory["책 · 원본#177192"]==3008,"overweight grant never debits the buyer")
	var boxed: Dictionary=shop.buy_merchant(7,1001,RUNTIME.Delivery.BOX)
	check(boxed.ok and host.gold==79980 and host.inventory["책 · 원본#177192"]==3008,"paid box keeps its 1001 bundles pending")
	shop.accept_load(JSON.parse_string(host.saved_json))
	check(boxed.ok and shop.claim(boxed.order_id).ok and host.inventory["책 · 원본#177192"]==6011 and not shop.claim(boxed.order_id).ok,"large order reloads and delivers once")
	goods.row.LimitCount=0
	goods.row.LimitServerCount=0
	shop.use_native=true
	host.inventory["book-1"]=8
	host.inventory["book-2"]=6
	var normal: Dictionary=shop.quote_merchant(7)
	check(normal.ok and normal.owned_count==8 and normal.goods[0].bless_raw==1 and shop.lookups==[1],"one normal lookup, same supplier token")
	shop.physical=true
	host.free_slots=5
	check(window._buy_requested(0).get("maximum",0)==1,"physical equipment uses a slot per unit")
	host.free_slots=2
	keypad.select()
	check(not window.last_purchase.ok and host.gold==79980,"changed slots block equipment before charge")
	host.free_slots=312
	var overweight: Dictionary=shop.buy_merchant(7,7000,RUNTIME.Delivery.BAG)
	check(not overweight.ok and str(overweight.reason).contains("무게") and host.gold==79980 and not shop._busy,"overweight equipment rejected before allocation")
	shop.physical=false
	shop.lookups.clear()
	goods.row.ItemBlessCodeID=2
	var blessed: Dictionary=shop.quote_merchant(7)
	check(blessed.ok and blessed.owned_count==6 and blessed.goods[0].bless_raw==2 and shop.lookups==[1,2],"a fresh quote resolves the actual blessed stack separately")
	host.free()

func synthetic() -> void:
	listing_validation()
	merchant_quantity()
	general_purchase()
	percent_purchase()
	var rt := FixtureRuntime.new()
	rt.clock = int(Time.get_unix_time_from_datetime_string("2026-12-10T00:00:00"))
	rt.dates = {
		11:{"Year":2019,"Month":8,"Day":28,"Hour":5,"Minute":0},
		12:{"Year":2020,"Month":8,"Day":26,"Hour":4,"Minute":59},
		21:{"Year":2030,"Month":1,"Day":2,"Hour":5,"Minute":0},
		31:{"Year":2026,"Month":1,"Day":1,"Hour":0,"Minute":0},
		32:{"Year":2027,"Month":1,"Day":1,"Hour":0,"Minute":0},
	}
	check(rt.merchant_time_refusal({"LimitStartTime":11,"LimitEndTime":12}) == ENDED + "2020-08-26)", "past end names the DateTimes_Korean end date")
	check(rt.merchant_time_refusal({"LimitStartTime":0,"LimitEndTime":12}) == ENDED + "2020-08-26)", "end only")
	check(rt.merchant_time_refusal({"LimitStartTime":21,"LimitEndTime":0}) == NOT_STARTED + "2030-01-02)", "future start names the start date")
	check(rt.merchant_time_refusal({"LimitStartTime":31,"LimitEndTime":32}) == RUNTIME.TIME_UNRESOLVED, "inside the window: still refused, never sold")
	check(rt.merchant_time_refusal({"LimitStartTime":11,"LimitEndTime":99}) == RUNTIME.TIME_UNRESOLVED, "an unresolved DateTimes_Korean ID keeps the old refusal")
	check(rt.merchant_time_refusal({"LimitStartTime":11,"LimitEndTime":12,"LimitStartHour":5}) == RUNTIME.TIME_UNRESOLVED, "LimitStartHour stays unresolved")
	check(rt.merchant_time_refusal({"LimitEndHour":3}) == RUNTIME.TIME_UNRESOLVED, "LimitEndHour stays unresolved")
	var boundary: int=int(Time.get_unix_time_from_datetime_string("2030-01-01T20:00:00"))
	check(rt.merchant_time_refusal({"LimitEndTime":21},boundary)==ENDED+"2030-01-02)" and rt.merchant_time_refusal({"LimitEndTime":21},boundary-1)==RUNTIME.TIME_UNRESOLVED,"Korean end date changes the refusal at 05:00 KST")
	check(rt.merchant_time_refusal({"LimitStartTime":21},boundary-1)==NOT_STARTED+"2030-01-02)" and rt.merchant_time_refusal({"LimitStartTime":21},boundary)==RUNTIME.TIME_UNRESOLVED,"start boundary never opens a timed sale")
	rt.calendar_offset_minutes=0
	check(rt.merchant_time_refusal({"LimitStartTime":21},boundary)==NOT_STARTED+"2030-01-02)","explicit calendar override stays effective")
	# ItemBlessCode semantics (ID -> Name): only Normal/Blessed/Cursed issue.
	rt.npc_definitions.source_semantics = {"item_bless_codes":{"0":"Invalid","1":"Normal","2":"Blessed","3":"Cursed","14":"Lost"}}
	check(rt.bless_code_issuable(1) and rt.bless_code_issuable(2) and rt.bless_code_issuable(3), "Normal, Blessed and Cursed rows issue")
	check(not rt.bless_code_issuable(0) and not rt.bless_code_issuable(14) and not rt.bless_code_issuable(7), "0 Invalid, 14 Lost and unknown codes are 미해석")
	rt.npc_definitions.source_semantics = {"item_bless_codes":{"0":"Invalid","1":"Normal","2":"Cursed","3":"Blessed"}}
	check(not rt.bless_code_issuable(2) and not rt.bless_code_issuable(3), "a code whose table name differs is not issued")
	# No name-keyword refusal left in quote_merchant.
	var source: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	var entry: String = source.get_slice("func quote_merchant(", 1).get_slice("\nfunc ", 0)
	check(entry.contains("_ready_for_action(internal)") and entry.contains("_quote_merchant_ready(id,quantity)"), "direct quotes recheck state before applying offer rules")
	var body: String = entry + source.get_slice("func _quote_merchant_ready(", 1).get_slice("\nfunc ", 0)
	check(not body.is_empty() and not body.contains("contains(\"기간\")") and not body.contains("contains(\"삭제\")") and not body.contains("contains(\"이벤트\")"), "quote_merchant has no item-name keyword check")
	check(body.contains("RETIRED_ITEMS.item(row.get(\"ItemClassID\"))") and body.contains("offer.item.get(\"TestItem\",false)"), "removed/retired lists and ItemClass.TestItem still refuse")
	check(body.contains("row_bless!=1") and body.contains("token[\"bless_raw\"]=row_bless"), "a blessed/cursed row goes through the 523 supplier with its own bless code")
	# Sale pricing: the BuyList unit only, +0 equipment only.
	var original: Dictionary = {"ok":true,"unit":250,"row":{"ID":77},"price_basis":"원본 매입행 #77 · Cost 500 × 50%"}
	var priced: Dictionary = AUTO._original_priced({"ok":true,"item_name":"x","quantity":3,"payment":120,"enhancement":0}, original, 3, 0)
	check(priced.get("ok",false) and int(priced.payment) == 750 and int(priced.unit_price) == 250 and str(priced.price_basis).contains("원본 매입행"), "a sale pays the BuyList unit × count")
	check(not AUTO._original_priced({"ok":true,"quantity":1,"payment":99,"enhancement":2}, original, 1, 0).get("ok",true), "the original buys +0 equipment only")
	check(not AUTO._original_priced({"ok":false,"reason":"r"}, original, 1, 0).get("ok",true), "a structural refusal stays a refusal")
	var host := NoShopHost.new()
	root.add_child(host)
	var service = AUTO.new()
	service.world = host
	var refused: Dictionary = service.sale_quote("HP 물약",1,"",host.inventory,host.item_instances,0,false)
	check(not refused.get("ok",true) and str(refused.get("reason","")).contains("원본 매입 목록"), "without the original BuyList nothing is bought (no TWILIGHT grade price): " + str(refused.get("reason","")))
	check(not service.set_native_price("117163",123).get("ok",true), "a self-set sale price is not taken")
	host.free()

## --- Actual Main with the pack ------------------------------------------------

func pack_route(runtime) -> void:
	var static_before: int = OS.get_static_memory_usage()
	var sell_rows: Array = []
	for row: Dictionary in runtime.catalog.rows("MerchantGoods"):
		if int(row.get("DialogActionTypeID",0)) == 1: sell_rows.append(row)
	world.level = 85
	world.gold = 2000000000
	# Memory of the on-demand date read (DateTimes_Korean through the shared
	# 523 definitions reader; nothing new is cached by the shop itself).
	var DEF: Script = preload("res://scripts/resources/current523_definition_rows.gd")
	evidence["dates_table_loaded_before"] = DEF._tables.has("DateTimes_Korean")
	var date_before: int = OS.get_static_memory_usage()
	var date_start: int = Time.get_ticks_usec()
	check(not runtime._limit_date(98901).is_empty(), "DateTimes_Korean resolves a MerchantGoods LimitEndTime ID")
	evidence["date_read_ms"] = (Time.get_ticks_usec() - date_start) / 1000
	evidence["date_read_static_kb_delta"] = (OS.get_static_memory_usage() - date_before) / 1024
	_time_rows(runtime, sell_rows)
	_bless_rows(runtime, sell_rows)
	_name_rows(runtime, sell_rows)
	_sales(runtime)
	evidence["static_memory_kb_delta_route"] = (OS.get_static_memory_usage() - static_before) / 1024

func _time_rows(runtime, sell_rows: Array) -> void:
	var timed: Array = []
	var hours: Array = []
	for row: Dictionary in sell_rows:
		if int(row.get("LimitStartHour",0)) != 0 or int(row.get("LimitEndHour",0)) != 0: hours.append(int(row.ID))
		if int(row.get("LimitStartTime",0)) != 0 or int(row.get("LimitEndTime",0)) != 0 or hours.has(int(row.ID)): timed.append(row)
	evidence["time_rows"] = timed.size()
	evidence["hour_rows"] = hours
	check(timed.size() == 36, "MerchantGoods has 36 time-limited sell rows: %d" % timed.size())
	var before: int = OS.get_static_memory_usage()
	var outcomes: Dictionary = {}
	var ids: Array[int]=[]
	for row: Dictionary in timed:ids.append(int(row.ID))
	var listed: Dictionary=runtime.merchant_listing(ids)
	for row: Dictionary in timed:
		var quote: Dictionary = runtime.quote_merchant(int(row.ID), 1)
		check(listed[int(row.ID)].get("reason")==quote.get("reason"),"shelf and direct refusal agree for %d" % int(row.ID))
		check(not quote.get("ok",false), "time-limited row %d is never sold" % int(row.ID))
		var reason: String = str(quote.get("reason",""))
		var kind: String = "ended" if reason.begins_with(ENDED) else "retired" if reason == RETIRED.REASON else reason
		outcomes[kind] = int(outcomes.get(kind,0)) + 1
		if RETIRED.item(row.get("ItemClassID")): check(reason == RETIRED.REASON, "a removed item row keeps the removed reason %d" % int(row.ID))
		else: check(reason.begins_with(ENDED) and reason.contains(" 20") and reason.ends_with(")"), "row %d names its ended original window: %s" % [int(row.ID), reason])
		if hours.has(int(row.ID)): check(reason == RUNTIME.TIME_UNRESOLVED, "hour row %d stays unresolved" % int(row.ID))
	evidence["time_outcomes"] = outcomes
	evidence["time_static_kb_delta"] = (OS.get_static_memory_usage() - before) / 1024

func _bless_rows(runtime, sell_rows: Array) -> void:
	var by_code: Dictionary = {}
	var outcomes: Dictionary = {}
	var bindings: Dictionary = {}
	for row: Dictionary in sell_rows:
		var code: int = int(row.get("ItemBlessCodeID",0))
		if code == 1: continue
		by_code[str(code)] = int(by_code.get(str(code),0)) + 1
		var item_id: int = int(row.ItemClassID)
		var quote: Dictionary = runtime.quote_merchant(int(row.ID), 1)
		var reason: String = str(quote.get("reason","")) if not quote.get("ok",false) else "OK"
		outcomes[reason] = int(outcomes.get(reason,0)) + 1
		check(not reason.contains("축복 상태 확인 필요") and not reason.contains("축복·강화 지급 조건"), "row %d is not refused for its bless code: %s" % [int(row.ID), reason])
		if quote.get("ok",false): check(int(quote.goods[0].get("bless_raw",-1)) == code and quote.goods[0].get("native_supply",false), "row %d is issued by the 523 supplier as bless %d" % [int(row.ID), code])
		if not code in [2,3]:
			check(reason == RUNTIME.BLESS_UNRESOLVED, "row %d bless code %d is 미해석" % [int(row.ID), code])
			continue
		if RETIRED.item(item_id): continue
		var binding: Dictionary = runtime._native_supply_binding(item_id, code)
		var suffix: String = " · 축복" if code == 2 else " · 저주"
		bindings["%d:%d" % [item_id, code]] = str(binding.get("name",""))
		check(str(binding.get("name","")).ends_with(suffix) and int(binding.get("record",{}).get("source_bless_raw",0)) == code, "item %d bless %d resolves to its own 523 %s stack: %s" % [item_id, code, suffix, str(binding.get("name",""))])
	evidence["bless_rows"] = by_code
	evidence["bless_outcomes"] = outcomes
	evidence["bless_bindings"] = bindings
	check(int(by_code.get("2",0)) == 25 and int(by_code.get("3",0)) == 16 and by_code.size() == 2, "41 blessed/cursed sell rows (25 + 16), no other code: %s" % str(by_code))
	# The shared 523 supplier issues each resolved bless stack (staged, no save).
	for key: String in bindings:
		var parts: PackedStringArray = key.split(":")
		var staged: Dictionary = preload("res://scripts/loot/patch523_stage_view.gd").stage_one(world, world.inventory.duplicate(true), world.item_instances.duplicate(true), int(world.gold), int(parts[0]), 2, int(parts[1]), {"kind":"shop_original_rules523_test"})
		var name: String = str(bindings[key])
		check(staged.get("ok",false) and int(staged.get("overrides",{}).get("inventory",{}).get(name,0)) >= 2, "the 523 supplier stages %s ×2 (%s)" % [name, str(staged.get("error",""))])

func _name_rows(runtime, sell_rows: Array) -> void:
	var keyword_rows: int = 0
	var name_only: Array = []
	var outcomes: Dictionary = {}
	for row: Dictionary in sell_rows:
		var item: Dictionary = runtime.catalog.record("ItemClass", int(row.ItemClassID))
		var name: String = str(item.get("Name",""))
		if not (name.contains("기간") or name.contains("삭제") or name.contains("이벤트")): continue
		keyword_rows += 1
		# Rows the old name match alone refused, whatever the buyer: a bound
		# (non-523-supplier) goods row, not removed/retired, not TestItem.
		var target: Dictionary = runtime._resolve(runtime._token(4, int(row.ItemClassID), 1), true, world.inventory, int(world.gold))
		var native: bool = not target.get("ok",false) or target.binding.get("native_supply",false) or target.binding.get("exact_native",false) or int(row.get("ItemBlessCodeID",1)) != 1
		if not native and not RETIRED.item(row.ItemClassID) and item.get("TestItem",false) != true: name_only.append(int(row.ID))
		var quote: Dictionary = runtime.quote_merchant(int(row.ID), 1)
		var reason: String = "OK" if quote.get("ok",false) else str(quote.get("reason",""))
		outcomes[reason] = int(outcomes.get(reason,0)) + 1
		if reason == "NPC 기간제·테스트 상품 조건 미확정": check(item.get("TestItem",false) == true, "row %d is refused only by ItemClass.TestItem, not by its name" % int(row.ID))
		if not RETIRED.item(row.ItemClassID) and reason == RETIRED.REASON: check(false, "row %d: a name is not a removed item" % int(row.ID))
	evidence["name_keyword_rows"] = keyword_rows
	evidence["name_keyword_outcomes"] = outcomes
	evidence["name_only_refused_before"] = name_only

func _sales(runtime) -> void:
	var auto = world.inventory_automation
	runtime._buy_rows = {}
	var before: int = OS.get_static_memory_usage()
	var first: Dictionary = runtime.buy_row(1)
	evidence["buy_list_cache_kb"] = (OS.get_static_memory_usage() - before) / 1024
	evidence["buy_list_items"] = runtime._buy_rows.size()
	check(runtime._buy_rows.size() == 1340 or runtime._buy_rows.size() > 1000, "the BuyList holds the original rows: %d" % runtime._buy_rows.size())
	# Every catalog name: a sale is the BuyList price or a refusal.
	var sellable: int = 0
	var refused_off_list: Array = []
	for name: Variant in world.loot_catalog.get("by_name",{}).keys():
		var record: Dictionary = world.loot_catalog.by_name[name]
		var slot: String = str(record.get("slot",""))
		var equipment: bool = not slot.is_empty() and slot not in ["consumable","material","currency"]
		var id: String = "probe-1" if equipment else ""
		var physical: Dictionary = {"probe-1":{"name":str(name),"level":0,"record":record}} if equipment else {}
		var quote: Dictionary = auto.sale_quote(str(name),1,id,{str(name):1},physical,0,false)
		var class_id: int = int(record.get("source_item_class_id",0))
		var priced: Dictionary = runtime.buy_list_price(class_id, int(record.get("source_bless_raw",1)))
		if quote.get("ok",false):
			sellable += 1
			check(priced.get("ok",false) and int(quote.payment) == int(priced.unit) and str(quote.price_basis).begins_with("원본 매입행"), "%s sells only at its BuyList price (%d)" % [str(name), int(quote.payment)])
		elif not priced.get("ok",false):
			refused_off_list.append(str(name))
			check(not str(quote.reason).contains("TWILIGHT") and not str(quote.get("price_basis","")).contains("TWILIGHT"), "%s: no TWILIGHT grade price" % str(name))
	evidence["catalog_names_sellable"] = sellable
	evidence["catalog_names_off_buy_list"] = refused_off_list.size()
	# A BuyList native stack: store-window quote and automation agree on the price.
	var sample: Dictionary = {}
	for item_id: int in runtime._buy_rows:
		if RETIRED.item(item_id): continue
		var native: Dictionary = runtime._native_supply_binding(item_id, 1)
		if native.is_empty() or native.get("native_equipment",false): continue
		var priced: Dictionary = runtime.buy_list_price(item_id, 1)
		if priced.get("ok",false): sample = {"id":item_id,"name":str(native.name),"unit":int(priced.unit)}; break
	if check(not sample.is_empty(), "a BuyList item has a 523 stack owner"):
		var committed: bool = SUPPLY.commit(world,[{"item_class_id":int(sample.id),"amount":3,"bless_raw":1,"enchant":0}],{"kind":"shop_original_rules523_test"})
		check(committed and int(world.inventory.get(sample.name,0)) >= 3, "BuyList item %s handed out" % sample.name)
		var receipt: String = ""
		for uid: Variant in world.item_instances:
			if world.item_instances[uid] is Dictionary and world.item_instances[uid].get("name") == sample.name: receipt = str(uid)
		var store_quote: Dictionary = runtime.sale_quote(str(sample.name), 1, receipt)
		var cost: int = int(runtime.catalog.record("ItemClass", int(sample.id)).get("Cost",0))
		var row: Dictionary = runtime.buy_row(int(sample.id))
		@warning_ignore("integer_division")
		var expected: int = cost * int(row.Percentage) * int(row.Amount) / 100
		check(store_quote.get("ok",false) and int(store_quote.unit) == expected and expected == int(sample.unit), "the original Store_All sale is ItemClass.Cost × Percentage / 100 (%d): %s" % [expected, str(store_quote.get("reason",""))])
		evidence["buy_list_sample"] = {"item_class_id":int(sample.id),"unit":expected}
	# Automatic selling: a target off the BuyList is refused in the cart.
	# The item must pass the existing target protection (_protected: lock,
	# quest, TestItem, ... checked before any price), so the refusal seen is
	# the BuyList one and not an earlier protection. One a merchant buys for
	# diamonds has its own refusal (2026-12-24, shop_points523_main_test).
	var off_list: String = ""
	for name: String in refused_off_list:
		if preload("res://scripts/exchange/hero_buyback523.gd").eligible(int(runtime.catalog.record("ItemClass", int(world.loot_catalog.by_name[name].get("source_item_class_id",0))).get("GradeID",0))): continue
		if str(world.loot_catalog.by_name[name].get("slot","")) in ["consumable","material"] and not name.contains("각인") and not auto._protected(name, "", "sell"):
			off_list = name; break
	if check(not off_list.is_empty(), "an unprotected catalog item off the BuyList exists"):
		var saved_state: Dictionary = auto.state.duplicate(true)
		var had: int = int(world.inventory.get(off_list,0))
		world.inventory[off_list] = had + 3
		var set_result: Dictionary = auto.set_target("sell", off_list, "", true, 0)
		check(not set_result.get("ok",true) and str(set_result.get("reason","")).contains("원본 매입 목록"), "an off-BuyList item cannot become an automatic sale target: " + str(set_result.get("reason","")))
		# A target saved before this rule (older save) is refused in the cart.
		var next: Dictionary = auto.state.duplicate(true)
		next["sell"] = [{"name":off_list,"id":"","keep":0,"identity":auto._identity(off_list,"")}]
		auto.state = next
		var plan: Dictionary = auto.preview("sell")
		# 2026-12-24: skipped with its reason; it no longer fails the other targets.
		check(plan.get("ok",false) and plan.cart.is_empty() and int(plan.payment) == 0 and plan.skipped.size() == 1 and str(plan.skipped[0]).contains("원본 매입 목록"), "automatic selling refuses a saved target %s (not on the BuyList): %s" % [off_list, str(plan.get("skipped",plan.get("reason","")))])
		var manual: Dictionary = auto.sale_quote(off_list, 1, "", world.inventory, world.item_instances, int(world.gold), false)
		check(not manual.get("ok",true) and str(manual.reason).contains("원본 매입 목록"), "the sale screen refuses it with the BuyList reason")
		auto.state = saved_state
		if had > 0: world.inventory[off_list] = had
		else: world.inventory.erase(off_list)
		evidence["auto_sell_refused"] = off_list

func verify_source_units() -> void:
	var source: Script=preload("res://scripts/resources/current523_definition_rows.gd")
	var evidence_units: Dictionary={"scope":"store.523_units","items":{},"carry":0,"sampled":0,"fractions":0,"zero":0,"capacity_keys":[]}
	for unit: Dictionary in source.rows("Unit"):
		if unit.Name!="Weight":continue
		var display: Array=source.related("UIUnit","UnitID",int(unit.ID))
		check(display.size()==1 and display[0].get("Denominator")==100,"one Weight UI unit of 100")
		if not display.is_empty():evidence_units.denominator=display[0].Denominator
	for kind: Dictionary in source.rows("BonusType"):
		if kind.get("Name")=="CarryPlus":evidence_units.carry=int(kind.ID)
	check(evidence_units.carry>0 and evidence_units.get("denominator")==100,"CarryPlus and authored display unit")
	for id: int in [233,630,140681,216053,337388,236381]:
		var item: Dictionary=source.row("ItemClass",id)
		var record: Dictionary=world._catalog_item_from_source_id("m523:item:%d"%id)
		var units: int=world.carried_weight.unit(str(record.name),world.item_weight_index) if not record.is_empty() else -1
		evidence_units.items[id]=[item.get("Weight"),units]
		if id==233:check(item.get("Weight")==351 and units==702,"#233 raw 351 is exactly 3.51 points in Main")
	for key: String in world.carried_weight._rows.keys():
		var row: Dictionary=world.carried_weight._rows[key]
		var proof: Dictionary=preload("res://scripts/item_options.gd")._bulk_source_weight_input(row,world._item_weight_rules().source_weight_policy)
		if not proof.get("ok",false) or world.item_weight_index.get(key)!=proof.weight:continue
		var raw: int=source.row("ItemClass",int(row.source_item_class_id)).Weight
		if raw>1 or (raw==0 and evidence_units.zero>=3) or (raw==1 and evidence_units.fractions>=3):continue
		if preload("res://scripts/loot/carried_weight523.gd").is_ammunition(row):continue
		check(world.carried_weight.total({key:100},world.item_weight_index)==raw*200,"authored 100-stack no ceil or default for "+str(row.source_item_class_id))
		evidence_units.sampled+=1
		if raw==0:evidence_units.zero+=1
		else:evidence_units.fractions+=1
		if evidence_units.sampled==6:break
	source.table_metadata("ItemClass")
	for entry: String in source._metadata:
		var table: String=entry.get_file().get_basename()
		if "Weight" in table or "Carry" in table or "StatBonus" in table or "AbilityBonus" in table:evidence_units.capacity_keys.append(table)
	print("SHOP_LIST_BENCH ",JSON.stringify(evidence_units))
