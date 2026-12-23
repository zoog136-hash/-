extends SceneTree
## Scrolls used from the original bag on actual Main: the enchant scroll an
## original quest gives raises its weapon, is spent once and not given again, a fire scroll changes only the elemental stage, and 속성 변환 / 제거
## change only the element, each for its original fee. A refused write changes
## nothing, and every result survives a reload. Needs the original 523 tables
## and UI. (Quest cards: quest_reward_cards523_test.)
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")
const FORGE=preload("res://scripts/ui/renewal_forge.gd")
const NAMED=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const ENCHANT_WINDOW=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const ELEMENT_MANAGEMENT=preload("res://scripts/equipment523/element_management.gd")
var failures: Array[String]=[]
var checks: int=0
var rejected: Dictionary={}
func check(ok: bool,label: String)->bool:
	checks+=1
	if not ok:failures.append(label);printerr("QUEST_SCROLL_ENCHANT_FAIL ",label)
	return ok
func _initialize()->void:run.call_deferred()
func reject(_path: String,candidate: Dictionary)->Error:
	rejected=candidate
	return ERR_FILE_CANT_WRITE

func use_from_bag(w: TwilightWorld, reference: String) -> void:
	var hud: Node=w.hud
	hud._close_workspace()
	# The bag stays open beside the window it opened.
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await process_frame
	if not check(hud.original_inventory_is_open(),"original bag is open"):return
	var view: RefCounted=hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for _attempt: int in 30:
		var slot: Control=view._hits.get(reference,{}).get("control")
		if is_instance_valid(slot):
			var point: Vector2=slot.get_global_transform_with_canvas()*(slot.size*0.5)
			if hud.original_inventory_hit_at(point).get("reference")==reference:
				hud.pointer_transfer.reset_tap_history()
				hud.lineage_inventory_ui.disarm_item_action()
				_tap(point)
				check(hud.lineage_inventory_ui.item_action_label(reference)=="사용","the bag shows 사용")
				_tap(point)
				await process_frame
				return
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	check(false,"owned item is reachable in the original bag")

func _tap(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)

func run()->void:
	if preload("res://tests/pack_presence.gd").absent(self,"QUEST_SCROLL_ENCHANT_RESULT","original scrolls from the bag"):return
	check(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"actual pinned original 523 archive")
	if failures.is_empty():await exercise()
	print("QUEST_SCROLL_ENCHANT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func exercise()->void:
	var w: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(w)
	root.size=Vector2i(2048,919)
	w.set_process(false);w.player.set_physics_process(false);w.field_population.set_process(false);w.save_timer=-100000
	check(QA.enter_game(w,"마검사"),"real class-selected Main")
	await process_frame # Let the normal deferred original HUD binding finish.
	w.level=55
	await exercise_quest_enchantment(w)
	await exercise_elemental_enchantment(w)
	await exercise_element_management(w)
	w.queue_free()
	await process_frame

func exercise_quest_enchantment(w: TwilightWorld)->void:
	var scroll_uid: String=""
	var quest_id: String=""
	for candidate: String in ["m523:quest:71934","m523:quest:72084","m523:quest:78102","m523:quest:81871","m523:quest:60022"]:
		var quest: Dictionary=w.quest_service.full(w.quest_service.index.get(candidate,{}))
		for req: Dictionary in quest.get("prerequisites",[]):
			if req.get("type_name")=="Quest":w.quest_service.claimed["m523:quest:"+str(int(req.Value))]=true
		w.quest_auto.refresh_context(w)
		if not w.quest_service.source.gate(w.quest_service.index.get(candidate,{}),w.quest_auto.context,w.quest_service.claimed,int(Time.get_unix_time_from_system())).is_empty():continue
		if not w.quest_auto.complete(w,[candidate]):continue
		for uid: String in w.item_instances:
			if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==6401:
				scroll_uid=uid
				quest_id=candidate
				break
		if not scroll_uid.is_empty():break
	check(not scroll_uid.is_empty(),"an actual eligible quest gives the engraved weapon scroll #6401")
	if scroll_uid.is_empty():return
	check(INV.commit(w,[{"item_class_id":27,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"supply the verified +0 registered weapon")
	var weapon_uid: String=""
	for uid: String in w.item_instances:
		if w.item_instances[uid].get("record",{}).get("source_item_class_id")==27:
			weapon_uid=uid
			break
	if weapon_uid.is_empty():return
	var scroll: String=w.item_instances[scroll_uid].name
	var previous_amount: int=int(w.inventory.get(scroll,0))
	var reference: String=scroll+"@@@"+scroll_uid
	var target: String=w.item_instances[weapon_uid].name+"@@@"+weapon_uid
	w.hud.refresh_inventory(w.inventory)
	check(FORGE.owned_scrolls(w.hud).any(func(row: Dictionary)->bool:return row.reference==reference and row.count==1),"enhancement chooser lists exact quest scroll")
	var gold_before: int=w.gold
	var rng_before: int=w.rng.state
	var save_before: String=FileAccess.get_sha256(w.save_path())
	await use_from_bag(w,reference)
	check(w.hud.enhancement_candidates.any(func(row: Dictionary)->bool:return row.target_id==target and row.success_chance==100.0),"original scroll selects its actual safe +0 weapon family")
	check(w.gold==gold_before and w.rng.state==rng_before and FileAccess.get_sha256(w.save_path())==save_before,"opening an enhancement does not debit or roll")
	var native: RefCounted=w.hud._original_enchant_window()
	check(native!=null,"enhancement chooser is the mounted original window")
	if native!=null:check(native.select_target(target).get("ok",false),"choose the verified target in the original window")
	var start: Callable=native._enchant_requested if native!=null else w.hud.enhancement_requested.emit.bind(scroll,target)
	rejected={}
	w.equipment_collections.test_save_writer=reject
	start.call()
	check(not rejected.is_empty(),"forced disk failure reaches the exact enhancement writer: "+w.hud.message_label.text)
	check(w.inventory.get(scroll,0)==previous_amount and w.item_instances[weapon_uid].level==0 and w.gold==gold_before and w.rng.state==rng_before and FileAccess.get_sha256(w.save_path())==save_before,"failed enhancement preserves the scroll, weapon, adena, RNG and save")
	w.equipment_collections.test_save_writer=Callable()
	start.call()
	check(not w.item_instances.has(scroll_uid) and w.inventory.get(scroll,0)==previous_amount-1 and w.item_instances[weapon_uid].level==1,"the successful roll debits the same quest scroll and raises the weapon: "+w.hud.message_label.text)
	w._load_game(true)
	check(not w.item_instances.has(scroll_uid) and w.item_instances[weapon_uid].level==1,"reload preserves the exact debit and enhancement result")
	check(not w.quest_auto.complete(w,[quest_id]) and w.inventory.get(scroll,0)==previous_amount-1,"the used reward is not given a second time")

func exercise_elemental_enchantment(w: TwilightWorld)->void:
	check(INV.commit(w,[{"item_class_id":2731,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog"}),"actual fire scroll supply uses its original ID")
	var scroll_uid: String=""
	var weapon_uid: String=""
	for uid: String in w.item_instances:
		var item_id: int=int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))
		if item_id==27:weapon_uid=uid
		if item_id==2731:scroll_uid=uid
	check(not scroll_uid.is_empty() and not weapon_uid.is_empty(),"the original fire scroll and its weapon have owned references")
	if scroll_uid.is_empty() or weapon_uid.is_empty():return
	var scroll: String=w.item_instances[scroll_uid].name
	var reference: String=scroll+"@@@"+scroll_uid
	var target: String=w.item_instances[weapon_uid].name+"@@@"+weapon_uid
	var ordinary: int=int(w.item_instances[weapon_uid].level)
	check(ordinary==1,"elemental candidate uses an ordinarily enhanced weapon")
	w.hud.refresh_inventory(w.inventory)
	await use_from_bag(w,reference)
	check(w.hud.enhancement_candidates.any(func(row: Dictionary)->bool:return row.target_id==target and row.level==0 and row.success_chance==30.0 and row.cost==1000),"fire scroll quotes original group 51 stage zero and adena for an ordinary +1 weapon")
	var native: RefCounted=w.hud._original_enchant_window()
	if native!=null:native.select_target(target)
	var start: Callable=native._enchant_requested if native!=null else w.hud.enhancement_requested.emit.bind(scroll,target)
	var rng:=RandomNumberGenerator.new()
	for seed: int in range(1,100):
		rng.seed=seed
		if rng.randf_range(0.0,100.0)<30.0:
			w.rng.seed=seed
			break
	var before: int=w.gold
	start.call()
	var weapon: Dictionary=w.item_instances.get(weapon_uid,{})
	check(not w.item_instances.has(scroll_uid) and weapon.get("element")=="fire" and weapon.get("element_level")==1 and weapon.get("level")==ordinary and w.gold==before-1000,"a fire enhancement saves only the elemental stage and spends the exact scroll and adena: "+w.hud.message_label.text)
	w._load_game(true)
	weapon=w.item_instances.get(weapon_uid,{})
	check(weapon.get("element")=="fire" and weapon.get("element_level")==1 and weapon.get("level")==ordinary and not w.item_instances.has(scroll_uid),"element, ordinary level and debit survive reload")

func exercise_element_management(w: TwilightWorld) -> void:
	var rows: Array[Dictionary]=[]
	for id: int in ELEMENT_MANAGEMENT.CONVERT_IDS+ELEMENT_MANAGEMENT.REMOVE_IDS:
		rows.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	w.gold=150000
	check(INV.commit(w,rows,{"kind":"twilight_debug_catalog"}),"all six original elemental management items have owned references")
	var ids: Dictionary={}
	for uid: String in w.item_instances:
		var id: int=int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))
		ids[id]=uid
	var weapon_uid: String=str(ids.get(27,""))
	var before_save: String=FileAccess.get_sha256(w.save_path())
	var before_rng: int=w.rng.state
	var forge_rows: Array=FORGE.owned_scrolls(w.hud)
	for row: Dictionary in rows:
		var id: int=row.item_class_id
		var uid: String=str(ids.get(id,""))
		if not ids.has(id):check(false,"missing native stack "+str(id));continue
		check(forge_rows.any(func(candidate: Dictionary) -> bool:return candidate.get("instance_id")==uid),"original enhancement scroll tab lists "+str(id))
		await use_from_bag(w,str(w.item_instances[uid].name)+"@@@"+uid)
		var window: RefCounted=w.hud._original_enchant_window()
		var convert: bool=id in ELEMENT_MANAGEMENT.CONVERT_IDS
		var mode: String="element_convert" if convert else "element_remove"
		check(window!=null and window.is_open() and window.last_result.get("mode")==mode and window.last_result.get("cost")== (100000 if convert else 0) and window.last_result.get("material_uid")==uid,"mounted original elemental picker and exact fee for "+str(id))
	check(w.gold==150000 and w.rng.state==before_rng and FileAccess.get_sha256(w.save_path())==before_save,"opening each picker changes neither save, adena, nor RNG")
	if weapon_uid.is_empty() or not ids.has(2751) or not ids.has(198031):return
	var convert_uid: String=ids[2751]
	await use_from_bag(w,str(w.item_instances[convert_uid].name)+"@@@"+convert_uid)
	var window: RefCounted=w.hud._original_enchant_window()
	if window==null or window.last_result.get("mode")!="element_convert":return
	check(window.select_target(weapon_uid).get("ok",false) and not window.last_result.get("can_enchant",false),"choose the owned weapon before choosing an element")
	check(not window._choose_property("fire").get("ok",false),"already applied element stays disabled")
	await press_element_button(window,ENCHANT_WINDOW.P_PROPERTY+"Nd_ButtonSet/Btn_Water_Normal")
	check(window.last_result.get("element_choice")=="water" and window.last_result.get("can_enchant",false),"actual original Water button enables conversion")
	var weapon_name: String=w.item_instances[weapon_uid].name
	w.ui_preferences.item_locks[weapon_name]=true
	await press_element_button(window,ENCHANT_WINDOW.P_SMELT_START)
	check(w.item_instances[weapon_uid].element=="fire" and w.item_instances.has(convert_uid) and FileAccess.get_sha256(w.save_path())==before_save,"a lock applied after selection still protects the weapon and scroll")
	w.ui_preferences.item_locks.erase(weapon_name)
	w.equipment_collections.test_save_writer=reject
	rejected={}
	await press_element_button(window,ENCHANT_WINDOW.P_SMELT_START)
	check(not rejected.is_empty() and rejected.get("gold")==50000,"actual original confirmation attempts the documented cost")
	check(w.item_instances[weapon_uid].element=="fire" and w.item_instances.has(convert_uid) and w.gold==150000 and w.rng.state==before_rng and FileAccess.get_sha256(w.save_path())==before_save,"failed write preserves weapon, scroll, currency, RNG, and save")
	w.equipment_collections.test_save_writer=Callable()
	await press_element_button(window,ENCHANT_WINDOW.P_SMELT_START)
	check(w.item_instances[weapon_uid].element=="water" and w.item_instances[weapon_uid].element_level==1 and w.item_instances[weapon_uid].level==1 and not w.item_instances.has(convert_uid) and w.gold==50000,"confirmed conversion changes only the element and consumes one exact scroll and the original fee")
	var remove_uid: String=ids[198031]
	await use_from_bag(w,str(w.item_instances[remove_uid].name)+"@@@"+remove_uid)
	window=w.hud._original_enchant_window()
	if window==null or window.last_result.get("mode")!="element_remove":return
	window.select_target(weapon_uid)
	await press_element_button(window,ENCHANT_WINDOW.P_SMELT_START)
	w._load_game(true)
	check(w.item_instances[weapon_uid].element=="" and w.item_instances[weapon_uid].element_level==0 and w.item_instances[weapon_uid].level==1 and not w.item_instances.has(remove_uid) and w.gold==50000,"removal only clears elemental values and both exact debits survive reload")

func press_element_button(window: RefCounted, suffix: String) -> void:
	var located: Dictionary=NAMED.locate(window._scene,window.node_keys(),suffix)
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	check(area is Control and area.is_visible_in_tree(),"visible authored control "+suffix)
	if not area is Control or not area.is_visible_in_tree():return
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
		await process_frame
