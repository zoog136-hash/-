extends "res://tests/original_storage_transfer_main_test.gd"
## 아이템 매입 상인 / 잡화상인 sale on the actual Main with real touches (user
## report 2026-12-01 "창고와 아이템 매입상인 여전히 안 되고").
## With the real 523 pack (--source523-pack, original UI pack): the items are
## handed out by 테스트 아이템 지급 (the phone pack's name-quantity rows,
## receipted original stacks, equipment, the 테스트 무기 마법 주문서 ×10 button),
## bought from the 잡화상인 with its original keypad, and an older save's name
## stack is loaded; then a screen touch on the town NPC opens its original
## Store_All, a touch on the 소지품 slot opens the original keypad, the count is
## entered with its digit buttons and 확 인 sells: the adena of the quote
## arrives and the bag gives up exactly that count, kept across save -> load.
## The NPC is the original 523 아이템 매입 상인 (EarthObjectClass 23,
## DialogActionType BuyList) and the 잡화상인 (TWILIGHT 근사 seller).
## Without the pack (CI) the same item forms run through the store window's
## sale contract. Everything written under user:// is put back.
const COORD := preload("res://scripts/maps/world_coordinates.gd")
const STORE := preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const RETIRED := preload("res://scripts/loot/retired_enhancement_items523.gd")
const STACK := preload("res://scripts/loot/current523_native_stack.gd")
var world: TwilightWorld
var metrics: Dictionary = {"sales":{}}

func run() -> void:
	root.size=Vector2i(2408,1080)
	snapshot_user("user://")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var controller: Variant=world.hud.get("original_main_ui_controller")
		var pack_mode: bool=is_instance_valid(controller) and controller.has_method("can_open_shop_window") and controller.call("can_open_shop_window")
		metrics["pack_mode"]=pack_mode
		if pack_mode:await _touch_route()
		else:_contract_route()
	print("ITEM_SELL_TOUCH_METRICS ",JSON.stringify(metrics))
	print("ITEM_SELL_TOUCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, bool(metrics.get("pack_mode", false)), "아이템 매입 상인 / 잡화상인 touch sale route")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

## --- Helpers -------------------------------------------------------------------

func _count(name: String) -> int:
	return int(world.inventory.get(name,0))

func _ids(name: String) -> Array:
	var out: Array=[]
	for id: String in world.item_instances:
		if str(world.item_instances[id].get("name",""))==name:out.append(id)
	out.sort()
	return out

func _scroll_stock(name: String) -> Dictionary:
	var receipts: Array=[]
	for id: String in _ids(name):
		var entry: Dictionary=world.item_instances[id]
		receipts.append({"physical_id":id,"quantity":entry.get(STACK.QUANTITY,0),"used":entry.get("source_native_stack_used_quantity",0),"receipt":entry.get(STACK.RECEIPT,{})})
	return {"native_count":_count(name),"bare_count":_count("무기 마법 주문서 (각인)"),"receipts":receipts.duplicate(true),"message":str(world.hud.message_label.text)}

## 테스트 아이템 지급 (선택 아이템 1개 임시 지급) pressed `times`.
func _grant(record: Dictionary, times: int) -> void:
	var hud: Node=world.hud
	hud.catalog_category="아이템"
	hud.selected_catalog_record=record
	for press: int in times:(hud.get("playtest_grant_button") as Button).pressed.emit()
	await frames(2)

## The bag key a 도감 test grant of `name` lands on. Since f17b0a483
## (2026-12-08, "a legacy catalog row that is exactly one 523 item becomes
## that item") a legacy name row with an exact 523 twin (고대 거인의 유물
## (각인), 귀환 주문서 (각인)) is
## granted as that 523 item under its "· 원본#<id>" key, not as a bare name.
func _bag_key(name: String) -> String:
	var twin: int=MIGRATION.native_twin_id(world,name)
	if twin<=0:return name
	var native: String=str(world._catalog_item_from_source_id("m523:item:%d" % twin).get("name",""))
	return native if not native.is_empty() else name
const MIGRATION := preload("res://scripts/loot/legacy_item_migration523.gd")

## One catalog record per item form the phone pack hands out.
func _forms() -> Dictionary:
	var wanted: Dictionary={"일반 (이름 수량)":"consumable_plain","이름 수량 재료":"material_plain","각인 이름 수량":"ammo_plain","장비":"equip_plain","원본 장비":"equip_native","원본 묶음":"consumable_native","원본 재료 묶음":"material_native"}
	var picks: Dictionary={}
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if not rec is Dictionary or RETIRED.record(rec):continue
		var name: String=str(rec.get("name",""))
		if name.is_empty() or name.contains("(각인)") and not wanted.values().has("ammo_plain"):continue
		var kind: String=("equip" if world._enhancement_kind_for_record(rec)!="" else str(rec.get("slot","x")))+("_native" if rec.get("source_m_native_item",false) else "_plain")
		for label: String in wanted:
			if wanted[label]==kind and not picks.has(label) and _sellable_somewhere(name,rec):picks[label]=rec
	return picks

## A record either the original buy rows or the existing buyback can price.
func _sellable_somewhere(name: String, rec: Dictionary) -> bool:
	var class_id: int=int(rec.get("source_item_class_id",0))
	if class_id<=0 and str(rec.get("sourceId","")).is_valid_int():class_id=int(str(rec.sourceId))
	if class_id>0 and not world.source_shop.buy_row(class_id).is_empty():return true
	return false

## A screen touch on the town NPC (the player stands beside it).
func _open_by_touch(npc: Dictionary) -> RefCounted:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	hud._close_workspace()
	var window: Variant=controller.get("_store_window")
	if window!=null and window.is_open():window.close()
	await frames(2)
	var at: Vector2=COORD.array_vector(npc.position)
	world.player.global_position=at+Vector2(40,0)
	world.player.clear_click_path()
	var point: Vector2=Vector2.INF
	for wait: int in 90:
		await process_frame
		var player_point: Vector2=COORD.world_to_screen(root,world.player.global_position)
		point=COORD.world_to_screen(root,at+Vector2(0,-28))
		if root.get_visible_rect().grow(-60).has_point(point) and player_point.distance_to(root.get_visible_rect().get_center())<260.0:break
	if not check(root.get_visible_rect().has_point(point),str(npc.name)+" is on screen"):return null
	var tries: Array=[]
	for attempt: int in 3:
		point=COORD.world_to_screen(root,at+Vector2(0,-28))
		await tap(point)
		await frames(6)
		window=controller.get("_store_window")
		tries.append({"point":point,"blocked":hud.blocks_world_input(point),"message":str(hud.message_label.text),"store":hud.original_main_ui_status.get("store_window",{})})
		if window!=null and window.is_open():break
	metrics["taps_"+str(npc.name)]=tries
	if not check(window!=null and window.is_open(),"a touch on "+str(npc.name)+" opens the original Store_All "+str(tries)):return null
	if window._tab.is_empty():
		var category: Control=_button_for(window._scene,"_set_tab",["all"])
		if not check(category!=null,"the original All category is reachable"):return null
		await tap(center(category))
		await frames(3)
		if not check(window._tab=="all","tap opens the sales inventory"):return null
	return window

func _bag_index(window: RefCounted, name: String, id: String) -> int:
	var rows: Array=window.bag_rows()
	for at: int in rows.size():
		if str(rows[at].name)==name and (id.is_empty() or str(rows[at].instance_id)==id):return at
	return -1

## Brings the bag grid line of `index` on screen, returns the slot control.
func _bag_slot(window: RefCounted, index: int) -> Control:
	var scene: Node=window.get("_scene")
	var slot: Control=_button_for(scene,"_bag_tapped",[index])
	if slot==null:return null
	var scroller: RefCounted=window.get("_bag")
	for attempt: int in 40:
		var point: Vector2=center(slot)
		var visible: Rect2=root.get_visible_rect().grow(-140)
		if visible.has_point(point):return slot
		var step: float=-60.0 if point.y>visible.end.y else 60.0
		var at: Vector2=Vector2(point.x,clampf(point.y,200.0,900.0))
		drag(at,Vector2(0,step))
		await frames(2)
		if not is_instance_valid(scroller.content):break
	return slot

func _calc_button(calc: RefCounted, path: String) -> Control:
	var located: Dictionary=TREE.locate(calc._scene,calc._out,path)
	if not located.get("ok",false):return null
	var node: Node=located.player.source_nodes[located.offset]
	return node.get_meta("source_button")._input_area if node.has_meta("source_button") else null

## Touch the bag slot, enter `count` on the original keypad, 확 인.
func _sell(window: RefCounted, name: String, id: String, count: int) -> Dictionary:
	var hud: Node=world.hud
	var out: Dictionary={"name":name,"id":id,"count":count,"bag_before":_count(name),"gold_before":int(world.gold)}
	var index: int=_bag_index(window,name,id)
	if index<0:out["result"]="no_bag_row";return out
	var slot: Control=await _bag_slot(window,index)
	if slot==null:out["result"]="no_slot";return out
	var point: Vector2=center(slot)
	if not root.get_visible_rect().has_point(point):out["result"]="offscreen";return out
	hud.message_label.text=""
	await tap(point)
	await frames(3)
	var calc: RefCounted=window.calculator
	if not calc.is_open():
		out["result"]="no_keypad:"+str(hud.message_label.text)
		return out
	out["maximum"]=calc.maximum
	for digit: String in str(count):
		var button: Control=_calc_button(calc,"Nd_Keypad/Btn_No_"+digit)
		if button==null:out["result"]="no_digit";calc.cancel();return out
		await tap(center(button))
	out["keypad_value"]=calc.value
	var select: Control=_calc_button(calc,"Btn_Select")
	if select==null:out["result"]="no_select";calc.cancel();return out
	await tap(center(select))
	await frames(4)
	out["message"]=str(hud.message_label.text)
	out["bag_after"]=_count(name)
	out["gold_after"]=int(world.gold)
	out["paid"]=int(world.gold)-int(out.gold_before)
	out["last_sale"]=window.get("last_sale")
	out["result"]="sold" if int(out.paid)>0 and int(out.bag_after)==int(out.bag_before)-count else "not_sold"
	return out

## --- Real 523 pack: touches on the original windows ------------------------------

func _touch_route() -> void:
	var hud: Node=world.hud
	if not check(hud.catalog_grant_tools_visible(),"the 테스트 아이템 지급 tool is available"):return
	var buyer: Dictionary={}
	var general: Dictionary={}
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		var actions: Array=npc.get("source523_actions",[])
		if buyer.is_empty() and "buyback" in actions and int(npc.get("source523_earth_object_class_id",0)) in [23,7238,7248,7258,7268]:buyer=npc
		if general.is_empty() and "shop" in actions and str(npc.get("name","")).contains("잡화상인"):general=npc
	metrics["buyer"]=str(buyer.get("name",""))
	metrics["general"]=str(general.get("name",""))
	check(not buyer.is_empty(),"the start town places the original 아이템 매입 상인 (EarthObjectClass 23, BuyList)")
	check(not general.is_empty(),"the start town places a 잡화상인")
	var forms: Dictionary=_forms()
	metrics["forms"]={}
	for label: String in forms:metrics.forms[label]=str(forms[label].name)
	# The engraved name-quantity ammo has no original buy row (no form to sell).
	# Original 523 only (#1513, 2026-12-09): the plain "장비" and "이름 수량
	# 재료" forms were Inven catalog_v19 rows (바람칼날의 단검, 고대 거인의 유물
	# (각인)) with no original record; no original BuyList row backs them, so
	# every sellable form left is one the original tables price.
	var required: Array=["일반 (이름 수량)","원본 장비","원본 묶음","원본 재료 묶음"]
	check(required.all(func(label: String) -> bool: return forms.has(label)),"every original sellable item form has a catalog record "+str(forms.keys()))
	for label: String in forms:await _grant(forms[label],3)
	# This button has its own fixed ItemClass override in
	# world.PLAYTEST_ORIGINAL_SCROLLS, independent of legacy catalog twins.
	var scroll_record: Dictionary=world._catalog_item_from_source_id("m523:item:6401")
	var scroll: String=str(scroll_record.get("name",""))
	var scroll_before: Dictionary=_scroll_stock(scroll)
	metrics["scroll_grant"]={"record":{"name":scroll,"sourceId":scroll_record.get("sourceId"),"source_item_class_id":scroll_record.get("source_item_class_id"),"source_m_native_item":scroll_record.get("source_m_native_item")},"before":scroll_before}
	if not check(scroll.ends_with(" · 원본#6401") and scroll_record.get("sourceId")=="m523:item:6401" and scroll_record.get("source_item_class_id")==6401 and scroll_record.get("source_m_native_item")==true,"the test scroll button has its original #6401 catalog record: "+str(metrics.scroll_grant)):return
	(hud.get("playtest_scroll_buttons")[0] as Button).pressed.emit()
	await frames(2)
	var scroll_after: Dictionary=_scroll_stock(scroll)
	metrics.scroll_grant["after"]=scroll_after
	check(int(scroll_after.native_count)-int(scroll_before.native_count)==10,"the 테스트 무기 마법 주문서 ×10 button adds exactly ten original #6401 scrolls: "+JSON.stringify(metrics.scroll_grant))
	# Older save: a plain name stack the save kept before receipts.
	var legacy: String=""
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if rec is Dictionary and not rec.get("source_m_native_item",false) and str(rec.get("slot",""))=="consumable" and world._enhancement_kind_for_record(rec)=="" and not RETIRED.record(rec) and _sellable_somewhere(str(rec.name),rec) and not forms.values().has(rec):
			legacy=str(rec.name);break
	if not legacy.is_empty():
		world.inventory[legacy]=int(world.inventory.get(legacy,0))+5
		check(world._save_game(true)==OK,"older-save stack written")
		world._load_game(true)
		await frames(4)
	world.gold=1000
	var items: Array=[]
	for label: String in forms:
		var plain: String=str(forms[label].name)
		var name: String=_bag_key(plain)
		if name!=plain:check(_count(plain)==0,label+" "+plain+" lands on its 523 key "+name+", not a bare name balance")
		var ids: Array=_ids(name)
		var receipt: bool=not ids.is_empty() and world.item_instances[ids[0]].has(STACK.RECEIPT)
		var physical: bool=not ids.is_empty() and not receipt
		items.append({"label":label,"name":name,"physical":physical,"receipt":receipt})
		check(_count(name)>=1,label+" was handed out: "+name+" "+str(_count(name)))
	# ItemClass 6401 무기 마법 주문서 (각인) has no BuyList row: refused as in the original.
	check(_count(scroll)>=10,"the granted original #6401 scroll stack remains available for the sale checks ("+scroll+")")
	items.append({"label":"각인 주문서 ×10","name":scroll,"physical":false,"receipt":not _ids(scroll).is_empty() and world.item_instances[_ids(scroll)[0]].has(STACK.RECEIPT),"refused":"원본 매입 대상이 아닙니다"})
	if not legacy.is_empty():items.append({"label":"옛 세이브 이름 수량","name":legacy,"physical":false,"receipt":false})
	for npc: Dictionary in [buyer,general]:
		if npc.is_empty():continue
		var tag: String="매입 상인" if npc==buyer else "잡화상인"
		var window: RefCounted=await _open_by_touch(npc)
		if window==null:continue
		check(window.sells(),tag+" buys from the 소지품 grid")
		var results: Dictionary={}
		# A 잡화상인 product bought with its own keypad, then sold back.
		if npc==general:
			var goods: Array=window.goods()
			for at: int in goods.size():
				var row: Dictionary=world.source_shop.catalog.merchant_offer(int(goods[at].id)).goods
				if bool(goods[at].ok) and not world.source_shop.buy_row(int(row.ItemClassID)).is_empty():
					world.gold=1000000
					var bought: Dictionary=window._buy_requested(at)
					if window.calculator.is_open():
						await tap(center(_calc_button(window.calculator,"Nd_Keypad/Btn_No_3")))
						await tap(center(_calc_button(window.calculator,"Btn_Select")))
						await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,window)
						await frames(3)
					var purchased: String=str(window.get("last_purchase").get("name",""))
					metrics["purchase"]={"request":bought,"last":window.get("last_purchase")}
					if not purchased.is_empty():items.append({"label":"상점 구매 영수증","name":purchased,"physical":not _ids(purchased).is_empty() and not world.item_instances[_ids(purchased)[0]].has(STACK.RECEIPT),"receipt":not _ids(purchased).is_empty() and world.item_instances[_ids(purchased)[0]].has(STACK.RECEIPT)})
					break
		for item: Dictionary in items:
			var name: String=item.name
			if _count(name)<1:results[item.label]={"result":"none_left"};continue
			var id: String=""
			var count: int=mini(2,_count(name))
			if item.physical:
				id=str(_ids(name)[0])
				count=1
			elif item.receipt:
				var index: int=_bag_index(window,name,"")
				id=str(window.bag_rows()[index].instance_id) if index>=0 else ""
				count=mini(2,int(world.item_instances.get(id,{}).get(STACK.QUANTITY,1))) if not id.is_empty() else 1
			var sold: Dictionary=await _sell(window,name,id,count)
			results[item.label]=sold
			if item.has("refused"):
				check(str(sold.result).contains(str(item.refused)) and _count(name)==int(sold.bag_before) and int(world.gold)==int(sold.gold_before),tag+" · "+str(item.label)+" is refused with the original reason, nothing changes: "+str(sold.result))
				continue
			check(sold.result=="sold",tag+" · "+str(item.label)+" ("+name+") is sold with touches: "+str(sold.result)+" "+str(sold.get("message",""))+" bag %d->%d gold +%d" % [int(sold.bag_before),int(sold.get("bag_after",-1)),int(sold.get("paid",0))])
			window=world.hud.original_main_ui_controller.get("_store_window")
			if window==null or not window.is_open():
				window=await _open_by_touch(npc)
				if window==null:break
		metrics.sales[tag]=results
		if window!=null:window.close()
	var bag: Dictionary=world.inventory.duplicate()
	var gold: int=int(world.gold)
	check(world._save_game(true)==OK,"save after the sales")
	world._load_game(true)
	await frames(4)
	var diff: Dictionary={}
	for name: Variant in bag:
		if int(world.inventory.get(name,0))!=int(bag[name]):diff[name]=[bag[name],world.inventory.get(name,0)]
	for name: Variant in world.inventory:
		if not bag.has(name):diff[name]=[0,world.inventory[name]]
	metrics["reload_diff"]=diff
	check(int(world.gold)==gold and diff.is_empty(),"the adena and the bag survive save -> load: gold %d -> %d %s" % [gold,int(world.gold),str(diff)])

## --- No pack (CI): the store window's sale contract -----------------------------

func _contract_route() -> void:
	var window: RefCounted=STORE.new()
	window.npc_name="[아이템 매입 상인] 아덴상단"
	window.set("_npc_buyback",true)
	check(window.sells(),"the original 아이템 매입 상인 (BuyList) buys")
	# A receipted original stack is one bag slot with its own receipt ID.
	var rows: Array=STORE.rows_of({"마물의 기운":3,"검":1,"귀환 주문서":4},{"11":{"name":"마물의 기운",STACK.RECEIPT:{}},"12":{"name":"검","level":2}})
	var by_name: Dictionary={}
	for row: Dictionary in rows:by_name[str(row.name)]=row
	check(by_name.get("마물의 기운",{}).get("native_stack",false) and by_name["마물의 기운"].instance_id=="11","a receipted stack row keeps its receipt ID as a stack slot")
	check(not by_name.get("검",{}).get("native_stack",false) and by_name.get("검",{}).get("count",0)==1 and by_name["검"].instance_id=="12","equipment stays one slot per physical item")
	check(by_name.get("귀환 주문서",{}).get("count",0)==4 and str(by_name["귀환 주문서"].instance_id).is_empty(),"a name stack is one slot with its count")
	var runtime: String=FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(runtime.contains("native_debit(name, quantity, id)") and runtime.contains("if not entry is Dictionary or not entry.has(STACK.RECEIPT): return fail(\"소모품에 장비 ID를 사용할 수 없습니다\")"),"the sale debits the tapped receipt; other IDs on a consumable stay refused")
	metrics["contract"]="no original UI pack: contract only"
