extends "res://tests/original_storage_transfer_main_test.gd"
## 창고 맡기기·찾기 for every item form on the actual Main (user list
## 2026-11-30 C "창고 찾기·맡기기 안 됨").
## The name-only rows (테스트 지급 이름 수량, 각인 묶음, 명예 코인 등) did
## nothing on a tap: their reference has no "@@@", and String.get_slice
## returns the whole text when the delimiter is absent, so the item name was
## read as a physical ID, the transfer limit came out 0 and the tap ended
## silently. Original equipment-like items (성물·지배석·낚싯대) kept one
## physical record per unit but moved by name only, so the bag pruned their
## records on deposit. Gear an older save kept by name only in the warehouse
## was not listed and could not be found.
## With the real 523 pack (--source523-pack, original UI pack): the items are
## handed out by 테스트 아이템 지급, the warehouse opens with a screen touch on
## the town 창고지기, every form is deposited with a touch on its 소지품 slot
## (원본 수량 키패드 -> 확 인 -> 예), kept across save -> load, and found again
## with a touch on its 창고 slot; the moved physical records keep their ID and
## record. Without the pack (CI) the same rows run through the TWILIGHT
## warehouse confirmation. Everything written under user:// is put back.
const COORD := preload("res://scripts/maps/world_coordinates.gd")
const WAREHOUSE := preload("res://scripts/warehouse/local_warehouse.gd")
var world: TwilightWorld
var pack_mode: bool = false
var metrics: Dictionary = {"forms":{}}

func run() -> void:
	root.size=Vector2i(2408,1080)
	snapshot_user("user://")
	_rules()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var controller: Variant=world.hud.get("original_main_ui_controller")
		pack_mode=is_instance_valid(controller) and controller.get("_pack")!=null and controller._pack.manifest.get("scenes",{}).has(STORAGE.ROOT)
		metrics["pack_mode"]=pack_mode
		if pack_mode:
			await _touch_route()
			await _from_level()
		else:await _fallback_route()
	print("WAREHOUSE_ITEM_FORMS_METRICS ",JSON.stringify(metrics))
	print("WAREHOUSE_ITEM_FORMS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode}, pack_mode, "original 창고 window touch route")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

## --- Rules (no Main) ----------------------------------------------------------

func _rules() -> void:
	check("이름".get_slice("@@@",1)=="이름","engine: get_slice returns the whole text without the delimiter (the reported cause)")
	var storage=WAREHOUSE.new()
	storage.stacks={"검":3}
	storage.instances={"7":{"name":"검","level":4}}
	var inventory: Dictionary={}
	var physical: Dictionary={}
	var found: Dictionary=storage.retrieve("검",2,"",inventory,physical,true,0,1000,1)
	check(found.get("ok",false) and inventory.get("검",0)==2 and physical.is_empty() and storage.instances.has("7") and storage.stacks.get("검",0)==1,"older name-only gear is found first, the +4 record stays stored")
	found=storage.retrieve("검",1,"",inventory,physical,true,0,1000,1)
	check(found.get("ok",false) and physical.get("7",{}).get("level",0)==4 and not storage.stacks.has("검"),"the stored +4 record comes back with its ID")
	storage.stacks={"검":1}
	storage.instances={}
	check(not storage.retrieve("검",1,"9",{},{},true,0,1000,1).get("ok",false),"a named ID that is not stored is still refused")
	check(not storage.retrieve("검",2,"",{},{},true,0,1000,1).get("ok",false),"never more than the stored units")
	storage.stacks={"물약":2}
	check(not storage.retrieve("물약",1,"",{},{},false,9223372036854775807,702,3).ok,"a saturated weight must not wrap into a successful transfer")
	check(not storage.retrieve("물약",2,"",{},{},false,1,1404,702).ok and storage.stacks["물약"]==2,"ordinary items cannot exceed capacity even by one unit")
	check(storage.retrieve("물약",2,"",{},{},false,0,1404,702).ok,"two whole-point items fit exactly")
	storage.stacks={"물약":WAREHOUSE.MAX_STORED}
	var bag: Dictionary={"물약":1}
	check(not storage.store("물약",1,"",bag,{},{},false).get("ok",false) and bag["물약"]==1 and storage.stacks["물약"]==WAREHOUSE.MAX_STORED,"cannot write an amount the warehouse would drop on load")

## --- Helpers -------------------------------------------------------------------

func _count(side: String, name: String) -> int:
	return int((world.inventory if side=="bag" else world.warehouse.stacks).get(name,0))

func _ids(side: String, name: String) -> Array:
	var out: Array=[]
	var instances: Dictionary=world.item_instances if side=="bag" else world.warehouse.instances
	for id: String in instances:
		if str(instances[id].get("name",""))==name:out.append(id)
	out.sort()
	return out

func _row(storage: RefCounted, side: String, name: String, id: String="") -> Dictionary:
	for row: Dictionary in storage.rows(side):
		if str(row.name)==name and (id.is_empty() or str(row.instance_id)==id):return row
	return {}

## The unit's identity: what a save -> load may not change (the load may
## compact the cached catalog copy of the record, never these).
const IDENTITY: Array[String]=["name","level","element","element_level","bless_state","source_m_reward_proof","sourceId"]
func _same(now: Dictionary, before: Dictionary, label: String) -> bool:
	var diff: Array=[]
	for key: String in IDENTITY:
		if not _equal(now.get(key),before.get(key)):diff.append(key)
	for key: String in ["source_item_class_id","source_bless_raw","name"]:
		if before.get("record",{}).get(key)!=now.get("record",{}).get(key):diff.append("record."+key)
	if now!=before:metrics["record_changes_"+label]={"keys":diff,"record_keys_before":before.get("record",{}).size(),"record_keys_now":now.get("record",{}).size(),"top_before":before.keys(),"top_now":now.keys()}
	return diff.is_empty()

## Value equality as a save reads it back (JSON numbers come back as float).
static func _equal(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size():return false
		for key: Variant in a:
			if not b.has(key) or not _equal(a[key],b[key]):return false
		return true
	if a is Array and b is Array:
		if a.size()!=b.size():return false
		for i: int in a.size():
			if not _equal(a[i],b[i]):return false
		return true
	if (a is int or a is float) and (b is int or b is float):return float(a)==float(b)
	return typeof(a)==typeof(b) and a==b

## A screen touch on the town 창고지기 (the player stands beside it).
func _open_by_npc() -> bool:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	if controller.storage_window_is_open():controller._storage_window.close()
	hud._close_workspace()
	await frames(2)
	var npc: Dictionary={}
	var best:=INF
	var place: Vector2
	for spawn: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if not "warehouse" in spawn.get("source523_actions",[]):continue
		var where=COORD.array_vector(spawn.position)
		var dist=where.distance_to(world.player.global_position)
		if dist>=best:continue
		var available=world.field_map.nearest_clear_point(where+Vector2(40,0),4,func(p):return world.field_renderer.actor_point_ok(p) and where.distance_to(p)<100)
		if not available.get("ok",false):continue
		npc=spawn
		best=dist
		place=available.position
	if not check(not npc.is_empty(),"a town 창고지기 is placed"):return false
	metrics["npc"]=str(npc.get("name",""))
	var at: Vector2=COORD.array_vector(npc.position)
	world.player.global_position=place
	world.player.clear_click_path()
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	var point: Vector2=Vector2.INF
	for wait: int in 90:
		await process_frame
		var player_point: Vector2=COORD.world_to_screen(root,world.player.global_position)
		point=COORD.world_to_screen(root,at+Vector2(0,-28))
		if root.get_visible_rect().grow(-60).has_point(point) and player_point.distance_to(root.get_visible_rect().get_center())<260.0:break
	if not check(root.get_visible_rect().has_point(point),"the 창고지기 is on screen"):return false
	var tries: Array=[]
	for attempt: int in 3:
		# A drawn pixel of the NPC body (displayed_body_pick, 4b355077).
		point=preload("res://tests/npc_touch_point.gd").screen_point(root,world,npc)
		await tap(point)
		await frames(6)
		tries.append({"point":point,"blocked":hud.blocks_world_input(point),"player":world.player.global_position.distance_to(at),"message":str(hud.message_label.text),"workspace":hud.workspace.visible})
		if controller.storage_window_is_open():break
	metrics["npc_taps"]=tries
	return check(controller.storage_window_is_open(),"a touch on the 창고지기 opens the original 창고 window "+str(hud.original_main_ui_status.get("storage_window",{})))

## Touch one slot, answer the original keypad (count > 1), then 모두 맡기기 / 모두 찾기.
func _move(side: String, name: String, id: String, count: int) -> String:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	var storage: RefCounted=controller._storage_window
	var row: Dictionary=_row(storage,side,name,id)
	if row.is_empty():return "no_row"
	var slot: Control=_slot(storage,side,STORAGE.reference_of(row))
	if slot==null:return "no_slot"
	var point: Vector2=center(slot)
	if not root.get_visible_rect().has_point(point):return "offscreen"
	hud.message_label.text=""
	await tap(point)
	await frames(3)
	if storage.calculator.is_open():
		await tap(center(_key(storage,"Nd_Keypad/Btn_No_%d" % count)))
		await tap(center(_key(storage,"Btn_Select")))
		await frames(2)
	var lines: Array=storage.cart.lines
	if lines.is_empty():return "not_listed:"+str(hud.message_label.text)
	if storage.cart.side!=side or lines.size()!=1 or int(lines[0].quantity)!=count:return "cart:"+str(lines.map(func(line: Dictionary) -> Array:return [line.name,line.quantity]))
	await tap(center(_button_for(storage._scene,"_cart_move",[])))
	await frames(4)
	return "ok:"+str(hud.message_label.text)

## 테스트 아이템 지급 (선택 아이템 1개 임시 지급) pressed `times`.
func _grant(record: Dictionary, times: int) -> void:
	var hud: Node=world.hud
	hud.catalog_category="아이템"
	hud.selected_catalog_record=record
	for press: int in times:(hud.get("playtest_grant_button") as Button).pressed.emit()
	await frames(2)

## The bag key a 도감 test grant of `name` lands on. Since f17b0a483
## (2026-12-08, "a legacy catalog row that is exactly one 523 item becomes
## that item") a legacy name row with an exact 523 twin (각인 장비 상자, the
## 무기 마법 주문서 (각인) ×10 button) is granted as that 523 item under its
## "· 원본#<id>" key, not as a bare name balance.
func _bag_key(name: String) -> String:
	var twin: int=MIGRATION.native_twin_id(world,name)
	if twin<=0:return name
	var native: String=str(world._catalog_item_from_source_id("m523:item:%d" % twin).get("name",""))
	return native if not native.is_empty() else name
const MIGRATION := preload("res://scripts/loot/legacy_item_migration523.gd")

## One catalog record per item form the phone pack hands out.
func _forms() -> Dictionary:
	var wanted: Dictionary={"일반 (이름 수량)":"consumable_plain","이름 수량 재료":"material_plain","각인 이름 수량":"ammo_plain","장비":"equip_plain","원본 장비 (각인)":"equip_native","원본 묶음":"consumable_native","원본 성물 개체":"relic_item_native"}
	var picks: Dictionary={}
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if not rec is Dictionary or RETIRED.record(rec):continue
		var kind: String=("equip" if world._enhancement_kind_for_record(rec)!="" else str(rec.get("slot","x")))+("_native" if rec.get("source_m_native_item",false) else "_plain")
		# #1149 (dd706fdc4, 2026-12-02): an item whose original ItemClass
		# IsStorable is false is not offered to the warehouse (original rule).
		# The deposit forms use storable rows; one such row is kept to assert
		# that refusal (NOT_STORABLE).
		if world._warehouse_record_deposit_blocked(rec):
			if kind=="relic_item_native" and not picks.has(NOT_STORABLE) and str(rec.get("name","")).length()>0:picks[NOT_STORABLE]=rec
			continue
		for label: String in wanted:
			if wanted[label]==kind and not picks.has(label) and str(rec.get("name","")).length()>0:picks[label]=rec
	return picks
## A storable original equipment record other than `taken`, by its bag key.
func _legacy_equipment_name(taken: String) -> String:
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if not rec is Dictionary or RETIRED.record(rec) or not rec.get("source_m_native_item",false):continue
		if world._enhancement_kind_for_record(rec)=="" or world._warehouse_record_deposit_blocked(rec):continue
		var name: String=str(rec.get("name",""))
		if name.is_empty() or name==taken:continue
		return _bag_key(name)
	return ""
const RETIRED := preload("res://scripts/loot/retired_enhancement_items523.gd")
const NOT_STORABLE := "원본 보관 불가 (IsStorable false)"

## --- Real 523 pack: touches on the original windows ------------------------------

func _touch_route() -> void:
	var hud: Node=world.hud
	if not check(hud.catalog_grant_tools_visible(),"the 테스트 아이템 지급 tool is available"):return
	var forms: Dictionary=_forms()
	# With the pinned 523 tables every 원본 성물 개체 catalog row is IsStorable
	# false: that form is then the refusal case (NOT_STORABLE) instead.
	var forms_ok: bool=forms.has(NOT_STORABLE)
	# Original 523 only (#1513, 2026-12-09): the plain "장비" form was an Inven
	# catalog_v19 row (바람칼날의 단검) with no original record, so equipment is
	# only the original 원본 장비 (각인) form now.
	for label: String in ["일반 (이름 수량)","이름 수량 재료","각인 이름 수량","원본 장비 (각인)","원본 묶음"]:forms_ok=forms_ok and forms.has(label)
	check(forms_ok,"every item form has a catalog record, plus one IsStorable-false original "+str(forms.keys()))
	metrics["storable_relic_form"]=forms.has("원본 성물 개체")
	for label: String in forms:await _grant(forms[label],3)
	(hud.get("playtest_scroll_buttons")[0] as Button).pressed.emit()
	await frames(2)
	var items: Dictionary={}
	for label: String in forms:
		var plain: String=str(forms[label].name)
		var name: String=_bag_key(plain)
		if name!=plain:check(_count("bag",plain)==0,label+" "+plain+" lands on its 523 key "+name+", not a bare name balance")
		var ids: Array=_ids("bag",name)
		var receipt: bool=not ids.is_empty() and world.item_instances[ids[0]].has(preload("res://scripts/loot/current523_native_stack.gd").RECEIPT)
		var physical: bool=not ids.is_empty() and not receipt
		items[label]={"name":name,"physical":physical,"receipt":receipt,"bag":_count("bag",name)}
		check(_count("bag",name)>=3 or (receipt and _count("bag",name)>=1),label+" was handed out "+name+" "+str(_count("bag",name)))
	var scroll: String=str(world._catalog_item_from_source_id("m523:item:6401").get("name",""))
	var scroll_ids: Array=_ids("bag",scroll)
	var scroll_receipt: bool=not scroll_ids.is_empty() and world.item_instances[scroll_ids[0]].has(preload("res://scripts/loot/current523_native_stack.gd").RECEIPT)
	items["각인 주문서 ×10"]={"name":scroll,"physical":false,"receipt":scroll_receipt,"bag":_count("bag",scroll)}
	check(_count("bag",scroll)>=10,"the 테스트 무기 마법 주문서 ×10 button hands out the engraved stack")
	if not await _open_by_npc():return
	var storage: RefCounted=hud.original_main_ui_controller._storage_window
	check(_row(storage,"bag","아데나").is_empty(),"아데나 is never offered to the warehouse (original rule)")
	# Deposit every form with a touch.
	var moved_ids: Dictionary={}
	for label: String in items:
		var item: Dictionary=items[label]
		var name: String=item.name
		var before_bag: int=_count("bag",name)
		var before_store: int=_count("store",name)
		var id: String=""
		var count: int=2
		var record_before: Dictionary={}
		if item.physical:
			id=str(_ids("bag",name)[0])
			record_before=world.item_instances[id].duplicate(true)
			count=1
		elif item.receipt:
			id=str(_row(storage,"bag",name).get("instance_id",""))
			count=mini(2,int(_row(storage,"bag",name).get("count",1)))
		var result: String=await _move("bag",name,id,count)
		metrics.forms[label]={"name":name,"deposit":result}
		if label==NOT_STORABLE:
			check(before_bag>=1 and result=="no_row" and _count("bag",name)==before_bag and _count("store",name)==before_store,label+" "+name+" is not offered to the warehouse and stays in the bag: "+result+" bag %d->%d store %d->%d" % [before_bag,_count("bag",name),before_store,_count("store",name)])
			items[label]["deposited"]=0
			continue
		var ok: bool=check(result.begins_with("ok") and _count("bag",name)==before_bag-count and _count("store",name)==before_store+count,label+" is deposited with a touch: "+result+" bag %d->%d store %d->%d" % [before_bag,_count("bag",name),before_store,_count("store",name)])
		if ok and item.physical:
			check(world.warehouse.instances.get(id,{})==record_before and not world.item_instances.has(id),label+" moves its own physical record into the warehouse")
			moved_ids[label]=[id,record_before]
		items[label]["deposited"]=count if ok else 0
	# Older save: gear the warehouse kept by name only. Before #1513 this used
	# the Inven "장비" row; it now uses another original equipment record than
	# the 원본 장비 (각인) form, so its name-only row stays apart from that
	# form's physical records.
	var legacy: String=_legacy_equipment_name(str(forms["원본 장비 (각인)"].name))
	check(not legacy.is_empty(),"a second storable original equipment record exists for the name-only row")
	world.warehouse.stacks[legacy]=int(world.warehouse.stacks.get(legacy,0))+1
	# Save -> load keeps both sides.
	var control_name: String=str(items["원본 장비 (각인)"].name)
	var control_id: String=str(_ids("bag",control_name)[0]) if not _ids("bag",control_name).is_empty() else ""
	var control: Dictionary=world.item_instances.get(control_id,{}).duplicate(true)
	var expected: Dictionary=world.warehouse.stacks.duplicate()
	check(world._save_game(true)==OK,"save after deposits")
	world._load_game(true)
	await frames(4)
	check(world.warehouse.stacks==expected,"the warehouse survives save -> load "+str(world.warehouse.stacks))
	metrics["control_bag_proof_same"]=_same(world.item_instances.get(control_id,{}),control,"control:reload")
	for label: String in moved_ids:
		metrics["proof_"+label]={"before":moved_ids[label][1].get("source_m_reward_proof"),"now":world.warehouse.instances.get(moved_ids[label][0],{}).get("source_m_reward_proof")}
	for label: String in moved_ids:
		check(_same(world.warehouse.instances.get(moved_ids[label][0],{}),moved_ids[label][1],label+":reload"),label+" physical record survives the reload")
	if not await _open_by_npc():return
	storage=hud.original_main_ui_controller._storage_window
	var unbacked: Dictionary={}
	for row: Dictionary in storage.rows("store"):
		if str(row.name)==legacy and str(row.instance_id).is_empty():unbacked=row
	check(int(unbacked.get("count",0))==1,"the older save's name-only gear is listed in the warehouse")
	# Withdraw every form with a touch.
	for label: String in items:
		var item: Dictionary=items[label]
		var count: int=int(item.get("deposited",0))
		if count<1:continue
		var name: String=item.name
		var before_bag: int=_count("bag",name)
		var id: String=str(moved_ids[label][0]) if moved_ids.has(label) else ""
		if item.receipt:id=str(_row(storage,"store",name).get("instance_id",""))
		var result: String=await _move("store",name,id,count)
		metrics.forms[label]["withdraw"]=result
		check(result.begins_with("ok") and _count("bag",name)==before_bag+count,label+" is found with a touch: "+result+" bag %d->%d" % [before_bag,_count("bag",name)])
		if moved_ids.has(label):
			check(_same(world.item_instances.get(id,{}),moved_ids[label][1],label+":withdraw") and not world.warehouse.instances.has(id),label+" comes back with its own physical record")
		storage=hud.original_main_ui_controller._storage_window
	var legacy_bag: int=_count("bag",legacy)
	var legacy_result: String=await _move("store",legacy,"",1)
	metrics["legacy_withdraw"]=legacy_result
	world._sync_item_instances()
	check(legacy_result.begins_with("ok") and _count("bag",legacy)==legacy_bag+1 and _ids("bag",legacy).size()==_count("bag",legacy) and _count("store",legacy)==0,"the older save's name-only gear is found and gets its own +0 record "+legacy_result)
	# Final save -> load: every form is back in the bag.
	check(world._save_game(true)==OK,"save after withdrawals")
	world._load_game(true)
	await frames(4)
	for label: String in items:
		var item: Dictionary=items[label]
		check(_count("store",str(item.name))==0 and _count("bag",str(item.name))==int(item.bag)+(1 if str(item.name)==legacy else 0),label+" is back in the bag after save -> load")
	for label: String in moved_ids:
		check(_same(world.item_instances.get(moved_ids[label][0],{}),moved_ids[label][1],label+":final"),label+" record is unchanged after the round trip")

## BonusType 8712 StorableOnEnchant: gear the warehouse refuses is taken from
## its original level on (CONTROL, 싸울아비 장검 (각인), has no such row).
const FROM_LEVEL := {629:7, 44932:8, 140701:4}
const CONTROL := 123772
func _from_level() -> void:
	var grants := preload("res://scripts/loot/patch523_item_inventory.gd")
	var units: Array=[]
	for id: int in [629,44932,140701,CONTROL]:
		for level: int in [int(FROM_LEVEL.get(id,10))-1,int(FROM_LEVEL.get(id,10))]:
			var known: Array=world.item_instances.keys()
			var done: bool=grants.commit(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":level}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
			var uid: String=""
			for key: String in world.item_instances:
				if not known.has(key):uid=key
			if not check(done and int(world.item_instances.get(uid,{}).get("level",-1))==level,"#%d +%d granted" % [id,level]):return
			units.append([id,level,uid,FROM_LEVEL.has(id) and level>=int(FROM_LEVEL[id])])
	if not await _open_by_npc():return
	var storage: RefCounted=world.hud.original_main_ui_controller._storage_window
	var gold: int=world.gold
	for unit: Array in units:
		var name: String=str(world.item_instances[unit[2]].name)
		var label: String="#%d +%d" % [unit[0],unit[1]]
		check(_row(storage,"bag",name,unit[2]).is_empty()!=unit[3],label+" is listed only from its original level")
		var entry: Dictionary=world.item_instances[unit[2]].duplicate(true)
		world._warehouse_transfer(name,1,"deposit",unit[2])
		check(world.warehouse.instances.has(unit[2])==unit[3] and world.item_instances.has(unit[2])!=unit[3],label+(" is stored" if unit[3] else " stays in the bag")+": "+world.hud.message_label.text)
		if unit[3]:check(_same(world.warehouse.instances[unit[2]],entry,label),label+" keeps its own record")
		elif FROM_LEVEL.has(unit[0]):check(world.hud.message_label.text=="+%d부터 창고에 보관할 수 있습니다" % FROM_LEVEL[unit[0]],label+" names the level: "+world.hud.message_label.text)
	check(world.gold==gold,"nothing is paid")
	check(world._save_game(true)==OK,"save with the enhanced gear stored")
	world._load_game(true)
	await frames(4)
	for unit: Array in units:
		if not unit[3]:continue
		check(int(world.warehouse.instances.get(unit[2],{}).get("level",-1))==unit[1],"#%d +%d is in the warehouse after a load" % [unit[0],unit[1]])
		world._warehouse_transfer(str(world.warehouse.instances.get(unit[2],{}).get("name","")),1,"withdraw",unit[2])
		check(int(world.item_instances.get(unit[2],{}).get("level",-1))==unit[1],"#%d +%d comes back" % [unit[0],unit[1]])

## --- No pack (CI): the TWILIGHT warehouse confirmation ------------------------

func _confirm(expected: bool, amount: int = 0) -> bool:
	await frames(2)
	var dialog: Node=world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not is_instance_valid(dialog):return not expected
	if dialog.quantity!=null and amount<=0:
		dialog.quantity.value=dialog.quantity.max_value
		await frames(2)
	elif dialog.quantity!=null:
		# Start at the displayed default, let the editor enter focus and then
		# type. Do not queue a second programmatic value update over the edit.
		var edit: LineEdit=dialog.quantity.get_line_edit()
		edit.grab_focus()
		await frames(2)
		edit.clear()
		edit.insert_text_at_caret(str(amount))
		await frames(2)
		if not check(edit.text==str(amount),"quantity shown before touch: "+edit.text):return false
	await tap(center(dialog.confirm_button))
	return expected and not is_instance_valid(dialog)

func _fallback_route() -> void:
	var hud: Node=world.hud
	var plain: String=""
	var gear: String=""
	# No original pack (CI): the test fixture's potion and sword
	# (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(world, ["potion", "sword"])
	for rec: Variant in world.catalog_db.get("아이템",[]):
		if not rec is Dictionary or rec.get("source_m_native_item",false) or RETIRED.record(rec):continue
		var name: String=str(rec.get("name",""))
		if name.is_empty() or name=="아데나" or name.contains("하프 엘릭서"):continue
		if gear.is_empty() and world._enhancement_kind_for_record(rec)!="":gear=name
		elif plain.is_empty() and str(rec.get("slot",""))=="consumable" and world._enhancement_kind_for_record(rec)=="":plain=name
	if not check(not plain.is_empty() and not gear.is_empty(),"catalog has a plain consumable and gear"):return
	world.inventory[plain]=int(world.inventory.get(plain,0))+3
	world._sync_item_instances()
	hud.open_warehouse()
	await frames(2)
	var screen: Object=hud.get("transaction_view")
	if not check(is_instance_valid(screen) and screen.has_method("request_drop"),"warehouse screen opens"):return
	var bag: int=_count("bag",plain)
	screen.request_drop(plain)
	await frames(3)
	var prompt: Node=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(prompt),"stack quantity dialog"):return
	var point: Vector2=center(prompt.confirm_button)
	await gesture(point,point+Vector2(0,-45),0)
	if not check(is_instance_valid(prompt) and _count("bag",plain)==bag,"a drag never approves a transfer"):return
	await tap(center(prompt.cancel_button))
	if not check(not is_instance_valid(prompt) and _count("bag",plain)==bag and _count("store",plain)==0,"tap cancel keeps both locations unchanged"):return
	screen.request_drop(plain)
	check(await _confirm(true) and _count("store",plain)==3 and _count("bag",plain)==bag-3,"a name-only row (no @@@ in its reference) is deposited")
	world.warehouse.stacks[gear]=1
	var rows: Array=screen.rows_for(false).filter(func(row: Dictionary) -> bool: return row.name==gear)
	check(rows.size()==1 and str(rows[0].instance_id).is_empty() and int(rows[0].count)==1,"an older save's name-only gear is listed in the warehouse")
	check(world._save_game(true)==OK,"save")
	world._load_game(true)
	await frames(2)
	check(_count("store",plain)==3 and _count("store",gear)==1,"both survive save -> load")
	hud.open_warehouse()
	await frames(2)
	screen=hud.get("transaction_view")
	screen.request_withdraw(gear)
	await _confirm(true)
	world._sync_item_instances()
	check(_count("store",gear)==0 and _count("bag",gear)>=1 and _ids("bag",gear).size()==_count("bag",gear),"the name-only gear is found and gets its own record")
	screen.request_withdraw(plain)
	await _confirm(true)
	check(_count("store",plain)==0 and _count("bag",plain)==bag,"the name-only stack is found")
	await _ammo_weight_boundary(plain)

## One isolated Main/profile. Only the no-pack catalog and quantities are
## fixtures. Use the shop ammo slot, live weight owner and transfer dialog.
func _ammo_weight_boundary(plain: String) -> void:
	var key: String="[테스트] 각인 화살"
	var rec: Dictionary={"name":key,"type":"탄약","slot":"ammo","sourceId":"fixture:arrow","source":"test_fixture","source_test_fixture":true,"source_item_class_id":337,"source_weight_raw":1,"weight":1,"storable":true,"droppable":false}
	world.catalog_db["아이템"].append(rec)
	world._index_catalog_item_sources()
	world._index_item_weights()
	var limit: int=world._carrying_capacity()
	world.item_weight_index[plain]=1
	var room: int=limit-world._inventory_total_weight()
	if not check(room>1 and world.carried_weight.unit(key,world.item_weight_index)==1 and world.carried_weight.scale==200,"ammo projection and free capacity"):return
	world.inventory[plain]+=room-1
	world.inventory[key]=198
	world.warehouse.stacks[key]=3
	world.mark_ownership_changed()
	var free: int=limit*int(world.carried_weight.scale)-world._inventory_weight_units()
	if not check(free==2 and world._save_game(true)==OK,"exactly two arrows of free capacity"):return
	world.hud.open_warehouse()
	await frames(2)
	var screen: Object=world.hud.get("transaction_view")
	screen.request_withdraw(key)
	check(await _confirm(true) and _count("bag",key)==198 and _count("store",key)==3,"one excess arrow must preserve the whole request")
	screen.request_withdraw(key)
	if not check(await _confirm(true,2),"confirm two arrows through warehouse quantity dialog"):return
	var moved: int=_count("bag",key)-198
	var status: String=str(world.hud.message_label.text)
	if not check(moved==2 and _count("store",key)==1,"warehouse exact fit failed: free=%d arrow=%d requested=2 moved=%d left=%d status=%s" % [free,world.carried_weight.unit(key,world.item_weight_index),moved,_count("store",key),status]):return
	screen.request_withdraw(key)
	check(await _confirm(true),"confirm last arrow")
	check(_count("bag",key)==200 and _count("store",key)==1,"full bag refuses the last stored arrow")
	world._load_game(true)
	await frames(2)
	check(_count("bag",key)==200 and _count("store",key)==1,"one committed withdrawal survives reload")
	metrics["ammo"]={"free_units":free,"one_unit":1,"accepted":moved,"bag":_count("bag",key),"warehouse":_count("store",key)}
