extends "res://tests/source_inventory_controls_main_test.gd"

const ITEM: int=887
const OLD: String="드래곤의 진주"
const KEY: String="드래곤의 진주 · 원본#887"
const BOXES: Dictionary={163153:30,206461:10}

func result_marker() -> String:return "DRAGON_PEARL_STACK_MAIN_RESULT"

func fallback() -> void:
	ck(not STACK.LEGACY_PLAIN_ORIGIN.is_empty(),"the original plain-to-receipt owner is available")

func exact(_archive: String) -> void:
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"normal Main boot with the verified 523 pack"):return
	ck(w._catalog_item_from_source_id("m523:item:887").name==KEY and SOURCE.row("ItemClass",1211).TestItem,
		"exact ordinary pearl is registered and same-label test version remains excluded")
	if not ck(w._save_game(true)==OK,"save an isolated existing character"):return
	w._load_game(true)
	ck(w.legacy_item_marker.get("schema")==2,"the earlier general migration has already run")
	if not _grant(ITEM,3):return
	var locked: String=_ids(ITEM)[0]
	w._set_item_locked(KEY+"@@@"+locked,true)
	w.inventory[KEY]=int(w.inventory[KEY])+2202
	w.inventory[OLD]=4
	w.quickslots[h.quickslot_index(5)]={"kind":"item","id":OLD}
	if not ck(w._save_game(true)==OK,"old plain keys and the locked peer persist together"):return
	w._load_game(true)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	ck(w.inventory.get(KEY)==2209 and not w.inventory.has(OLD) and w.quickslots[h.quickslot_index(5)].get("id")==KEY,
		"reload folds the same legacy pearl and follows the saved quickslot")
	controller=h.original_main_ui_controller
	if not h.original_inventory_is_open():h.toggle_inventory()
	await frames()
	if not ck(controller.inventory_is_open(),"original bag opened"):return
	bag=h.lineage_inventory_ui
	view=controller._inventory_view
	ck(_amounts()==[3,2206] and w._item_locked(KEY,locked),"bag shows a merged ordinary stack and a separate locked stack")
	for id: int in BOXES:
		if not _grant(id,1):return
		var reference: String=_reference(id)
		if not ck(not reference.is_empty(),"exact original box added #%d" % id):return
		var previous: int=int(w.inventory[KEY])
		if not await _use_bag(reference):return
		ck(_reference(id).is_empty() and int(w.inventory.get(KEY,0))==previous+int(BOXES[id]),"opening the source box grants the pinned pearl quantity #%d" % id)
		ck(_amounts()==[3,previous+int(BOXES[id])-3],"the new acquisition does not create another unlocked pearl slot")
		h._close_workspace()
		h.original_main_ui_controller.close_item_tooltip()
		await frames()
	if h.original_inventory_is_open():h.toggle_inventory()
	await frames()
	var quick: Control=h.original_quickslot_control(5)
	if not await tap(quick,"the original quickslot with the migrated pearl"):return
	ck(int(w.inventory.get(KEY,0))==2248 and int(STACK.proof(w,locked).get("remaining",0))==3,"quickslot uses one unlocked pearl, preserving the locked receipt")
	ck(w._save_game(true)==OK,"save the merged ordinary stock and one debit")
	w._load_game(true)
	ck(int(w.inventory.get(KEY,0))==2248 and w._item_locked(KEY,locked) and int(STACK.proof(w,locked).get("remaining",0))==3,
		"reload preserves the exact debit and locked receipt")
	var unlocked: Array[String]=_ids(ITEM).filter(func(uid: String)->bool:return not w._item_locked(KEY,uid))
	if not ck(unlocked.size()==1,"one unlocked receipt after reload"):return
	w._warehouse_transfer(KEY,2,"deposit",unlocked[0])
	ck(int(w.inventory.get(KEY,0))==2246 and int(w.warehouse.stacks.get(KEY,0))==2,"warehouse owner stores two exact units")
	var stored: Array=w.warehouse.instances.keys().filter(func(uid: String)->bool:return w.warehouse.instances[uid].name==KEY)
	if not ck(stored.size()==1,"the original warehouse retains one partial receipt"):return
	w._warehouse_transfer(KEY,2,"withdraw",stored[0])
	ck(int(w.inventory.get(KEY,0))==2248 and not w.warehouse.stacks.has(KEY) and _ids(ITEM).size()==2 and w._item_locked(KEY,locked),
		"withdrawing rejoins the unlocked pile and preserves the independently locked stock")

func _grant(id: int, quantity: int) -> bool:
	return ck(SUPPLY.commit(w,[{"item_class_id":id,"amount":quantity,"bless_raw":1,"enchant":0}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"original grant #%d" % id)

func _ids(id: int) -> Array[String]:
	var ids: Array[String]=[]
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id:ids.append(uid)
	return ids

func _reference(id: int) -> String:
	var ids: Array[String]=_ids(id)
	return "%s@@@%s" % [str(w.item_instances[ids[0]].name),ids[0]] if not ids.is_empty() else ""

func _amounts() -> Array[int]:
	var result: Array[int]=[]
	for row: Dictionary in bag._inventory_entries():
		if str(row.name) in [KEY,OLD]:result.append(int(row.amount))
	result.sort()
	return result

func _use_bag(reference: String) -> bool:
	if not h.original_inventory_is_open():h.toggle_inventory();await frames()
	h.pointer_transfer.reset_tap_history()
	bag.disarm_item_action()
	h.original_inventory_scroll_by(4096.0)
	for _attempt: int in 18:
		var control: Control=view._hits.get(reference,{}).get("control")
		if is_instance_valid(control) and view.hit_at(control.get_global_transform_with_canvas()*(control.size*0.5)).get("reference")==reference:
			if not await tap(control,"exact original box slot"):return false
			if not ck(bag.item_action_armed(reference),"the box use action is armed"):return false
			return await tap(view._hits.get(reference,{}).get("control"),"second touch opens the exact box")
		h.original_inventory_scroll_by(-160.0)
		await process_frame
	return ck(false,"no visible source box slot")
