extends "res://tests/audited_held_item_uses_main_test.gd"

const SERVICE = preload("res://scripts/refine523/bless_refine523_service.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const NAMED = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const EXPECTED = {
	183:[14,3732,249,1], 118682:[24,117544,423,90], 192664:[34,192654,322,500],
	117534:[24,117544,424,90],
}
## "상급 용해제 (이벤트)": an event item, excluded from the game since 2026-12-02
## (item_label_exclusions523.gd). Before that this test dissolved with it.
const EVENT_SOLVENT := 149423
## The owner's internal reason (patch523_monster_drops.gd); the screen shows
## its original 523 sentence (use_refusal_text.gd, phone report 2026-11-30).
const EXPIRED_REASON := "원본 사용 기한 만료 · 보유 아이템은 보존"

class BalanceProbe extends Node:
	var inventory: Dictionary = {}
	var item_instances: Dictionary = {}

var outcomes: Dictionary = {}

func run() -> void:
	var probe := BalanceProbe.new()
	probe.inventory["exact"] = 3
	check(STACK.plain_balance_remaining(probe,"exact")==3,"a plain balance needs no receipt mutation")
	probe.item_instances["foreign"]={"name":"exact"}
	check(STACK.plain_balance_remaining(probe,"exact")==0,"an ambiguous physical owner protects the plain balance")
	probe.free()
	if "--runtime" in OS.get_cmdline_user_args():
		var previous: bool = "--pre-upgrade" in OS.get_cmdline_user_args()
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and FileAccess.file_exists(ACCOUNT.DEFAULT_PATH)==previous,
				"expected isolated fresh or pre-upgrade save") and check(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and IMAGES.selection_status().get("ready",false),
				"pinned original definitions and item image pack"):
			root.size=Vector2i(2048,919)
			if await start_main():
				world._clear_drops()
				world._clear_monsters()
				await _runtime(previous)
			if is_instance_valid(world):
				world.queue_free()
				await process_frame
	ACCOUNT.session.clear()
	print("SELECTED_SOLVENT523_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"outcomes":outcomes}, "--runtime" in OS.get_cmdline_user_args(), "solvent on actual Main with original definitions and item images", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func _runtime(previous: bool) -> void:
	if not check(hud.requires_original_inventory_ui(),"actual original bag is required"):return
	var normal: String = str(world.source_item_definition(183).get("native_record",{}).get("name",""))
	if previous:
		if not check(quantity(normal)==3 and ref_for(183).is_empty(),"cold boot restores the pre-upgrade purchase as a plain count"):return
	else:
		if not await _buy_normal(normal):return
	var grants: Array = []
	for id: int in EXPECTED:
		if id!=183 and previous:continue
		grants.append(_grant(int(EXPECTED[id][2]),2))
		if id!=183:grants.append(_grant(id,2))
	if not check(INV.commit(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),
			"exact equipment and solvent fixtures granted by the production supplier"):return
	_check_event_solvent()
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	var chosen_normal: String=ref_for(183)
	if chosen_normal.is_empty():chosen_normal=normal
	await _exercise(183,chosen_normal,false)
	if not previous:
		for id: int in EXPECTED:
			if id==183:continue
			await _exercise(id,ref_for(id),id==192664)
		await _check_expired()
		_check_mixed_legacy_adoption(normal)
		for id: int in [117904,120622]:
			check(SERVICE.solvent_use_profile(world.source_item_definition(id)).is_empty(),"original test solvent stays excluded #%d" % id)
	check(EXPECTED.size()==4 and outcomes.size()==(1 if previous else EXPECTED.size()),"all expected solvent flows completed")

func _grant(id: int, amount: int) -> Dictionary:
	return {"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}

func _buy_normal(normal: String) -> bool:
	const OFFER := 1954
	var quote: Dictionary = world.source_shop.quote_merchant(OFFER,3)
	if not check(quote.get("ok",false) and quote.get("name")==normal and quote.get("npc_merchant_id")==13,
			"original merchant 13 has offer 1954 for the exact original solvent"):return false
	var rule: Dictionary=world.source_shop.npc_definitions.rule_for(13)
	var spawn_id: int=int(rule.spawn_id)
	var class_id: int=int(rule.earth_object_id)
	var npc_id: String="m523npc:%d" % spawn_id
	var npc: Dictionary=TOWN.record(world,npc_id)
	if npc.is_empty():
		# Map geometry is optional in this item fixture. Keep the original NPC
		# spawn/class/shop relation when placing it next to the player.
		var source: Dictionary=SOURCE.row("EarthObjectClass",class_id)
		var actions: Array=TOWN.actions_for_class(class_id)
		if not check(SOURCE.row("EarthObjectSpawn",spawn_id).get("EarthObjectClassID")==class_id and actions.has("shop"),
				"fixture uses the original NPC spawn and merchant"):return false
		if world.field_map==null:
			world.field_map=PlayableField.new()
			world.field_map.data={"npc_spawn":[]}
		var position: Vector2=world.player.global_position
		npc={"id":npc_id,"name":TOWN.display_name(TOWN._first("DescData_Korean",int(source.DescID)).get("Description","")).display,
			"source523_earth_object_class_id":class_id,"source523_actions":actions,"position":[position.x,position.y]}
		world.field_map.data["npc_spawn"].append(npc)
	else:
		world.player.global_position=Vector2(npc.position[0],npc.position[1])
	var gold: int=world.gold
	world._open_town_npc_function(npc)
	var store: RefCounted=hud.original_main_ui_controller._store_window
	if not check(store!=null and store.is_open(),"original Store_All opens from its NPC"):return false
	var index: int=store.goods().find_custom(func(row: Dictionary)->bool:return int(row.id)==OFFER)
	if not check(index>=0 and store._buy_requested(index).get("calculator",false),"original store quantity step opens"):return false
	store.calculator.press_digit(3)
	store.calculator.select()
	await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,store)
	var bought: bool=check(store.last_purchase.get("ok",false) and int(world.inventory.get(normal,0))==3
			and gold-world.gold==int(quote.payment.amount),"original merchant delivers three selected solvents at the quoted total")
	store.close()
	await process_frame
	return bought

func _equipment_refs(id: int) -> Array[String]:
	var result: Array[String]=[]
	for uid: String in world.item_instances:
		var entry: Dictionary=world.item_instances[uid]
		if entry.get("record",{}).get("source_item_class_id")==id:result.append(str(entry.name)+"@@@"+uid)
	return result

func _exercise(id: int, reference: String, quickslot: bool) -> void:
	var spec: Array=EXPECTED[id]
	var targets: Array[String]=_equipment_refs(spec[2])
	if not check(not reference.is_empty() and targets.size()==2 and quantity(reference)>=2,"solvent and two distinct targets #%d" % id):return
	var target: String=targets[0]
	var uid: String=target.get_slice("@@@",1)
	var other: String=targets[1].get_slice("@@@",1)
	world._set_item_locked(targets[1],true)
	var initial: int=quantity(reference)
	var output_name: String=str(world.source_item_definition(spec[1]).native_record.name)
	var powder: int=int(world.inventory.get(output_name,0))
	var gold: int=world.gold
	var initial_file: String=FileAccess.get_sha256(world.save_path())
	var rng: int=world.rng.state
	var solvent_uid: String=reference.get_slice("@@@",1) if reference.contains("@@@") else ""
	var receipt: Dictionary=STACK.proof(world,solvent_uid).get("receipt",{}).duplicate(true)
	if not await _open(id,reference,target,targets[1],false):return
	check(FileAccess.get_sha256(world.save_path())==initial_file,"opening the original confirmation does not write #%d" % id)
	await _press_popup("Btn_Cancel")
	check(quantity(reference)==initial and world.item_instances.has(uid) and FileAccess.get_sha256(world.save_path())==initial_file,
			"cancel preserves the solvent, target and file #%d" % id)
	if not await _open(id,reference,target,targets[1],false):return
	staged_write.clear()
	world.equipment_collections.test_save_writer=reject_write
	await _press_popup("Btn_Yes")
	world.equipment_collections.test_save_writer=Callable()
	check(not staged_write.is_empty() and quantity(reference)==initial and world.item_instances.has(uid)
			and int(world.inventory.get(output_name,0))==powder and world.rng.state==rng and world.gold==gold
			and FileAccess.get_sha256(world.save_path())==initial_file and hud.message_label.text.contains("저장 실패"),
			"actual write rejection rolls back all state #%d" % id)
	if not await _open(id,reference,target,targets[1],quickslot):return
	var popup: RefCounted=hud.original_main_ui_controller._dissolve_popup
	await _press_popup("Btn_Yes")
	var committed: String=FileAccess.get_sha256(world.save_path())
	check(not popup._confirm().get("ok",false) and FileAccess.get_sha256(world.save_path())==committed,"a stale confirm cannot debit again #%d" % id)
	var locked: bool=world._item_locked(targets[1].get_slice("@@@",0),other)
	check(quantity(reference)==initial-1 and not world.item_instances.has(uid) and world.item_instances.has(other)
			and locked and int(world.inventory.get(output_name,0))==powder+int(spec[3]) and world.gold==gold and world.rng.state==rng,
			"one selected item and one solvent trade for the exact powder; locked stock is preserved #%d" % id)
	if not solvent_uid.is_empty():
		var proof: Dictionary=STACK.proof(world,solvent_uid)
		check(proof.get("used")==1 and proof.get("receipt")==receipt,"the original receipt records just one unit #%d" % id)
	else:
		check(ref_for(id).is_empty(),"plain stock is debited without fabricating a receipt")
	hud.toggle_inventory()
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	check(quantity(reference)==initial-1 and not world.item_instances.has(uid) and world.item_instances.has(other)
			and int(world.inventory.get(output_name,0))==powder+int(spec[3]),"durable reload preserves the exact debit and output #%d" % id)
	outcomes[id]={"before":initial,"after":quantity(reference),"powder_id":spec[1],"powder_amount":int(world.inventory.get(output_name,0))-powder,"quickslot":quickslot,"plain":solvent_uid.is_empty()}

func _open(id: int, reference: String, target: String, locked: String, quickslot: bool) -> bool:
	if quickslot:
		if hud.original_inventory_is_open():hud.toggle_inventory()
		var slot: int=hud.quickslot_index(5)
		hud.quickslot_assignment_requested.emit(slot,"item",reference)
		var control: Control=hud.original_quickslot_control(5)
		if not check(is_instance_valid(control),"actual original quickslot is visible"):return false
		var point: Vector2=center(control)
		touch(point,true)
		touch(point,false)
		await process_frame
	elif not await bag_use(reference):
		return false
	var bag: Control=hud.lineage_inventory_ui
	if not check(hud.original_inventory_is_open() and bag._solvent_reference==reference,
			"the selected solvent arms the original bag target action #%d" % id):return false
	if not check(is_instance_valid(await _bag_control(reference)) and _icon(reference,id) and bag.item_action_kind(locked).is_empty(),
			"original solvent icon is visible and the locked target has no action #%d" % id):return false
	var hit: Control=await _bag_control(target)
	if not check(is_instance_valid(hit),"the actual target has a tappable row #%d" % id):return false
	var point: Vector2=center(hit)
	touch(point,true)
	touch(point,false)
	if not check(bag.item_action_label(target)=="용해","physical target has the original bag action #%d" % id):return false
	touch(point,true)
	touch(point,false)
	await process_frame
	var popup: RefCounted=hud.original_main_ui_controller._dissolve_popup
	return check(is_instance_valid(popup) and popup.is_open() and popup.last_result.get("member")==popup.ROOT
			and popup.last_result.get("output_item_class_id")==EXPECTED[id][1] and popup.last_result.get("total")==EXPECTED[id][3]
			and popup.last_result.get("picture",false),"original confirmation shows exact powder amount and icon #%d" % id)

func _bag_control(reference: String) -> Control:
	var view: RefCounted=hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for attempt: int in range(18):
		var control: Control=view._hits.get(reference,{}).get("control")
		if is_instance_valid(control) and view.hit_at(center(control)).get("reference")==reference:return control
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	return null

func _press_popup(name_value: String) -> void:
	var popup: RefCounted=hud.original_main_ui_controller._dissolve_popup
	var paths: Dictionary={}
	popup._tree.bind(popup.ROOT,"",[],{},paths)
	var found: Dictionary=NAMED.locate(popup._scene,paths,name_value)
	var node: Node=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	if not check(is_instance_valid(node) and node.has_meta("source_button"),"original confirmation button "+name_value):return
	var point: Vector2=center(node.get_meta("source_button").get("_input_area"))
	touch(point,true)
	touch(point,false)
	await process_frame
	check(not popup.is_open(),name_value+" closes the original popup")

func _check_event_solvent() -> void:
	var definition: Dictionary=world.source_item_definition(EVENT_SOLVENT)
	check(not SERVICE.solvent_use_profile(definition).is_empty() and RETIRED.DISPLAY_IDS.item(EVENT_SOLVENT),
			"only the event label excludes the otherwise complete solvent")
	var before: Dictionary=world.inventory.duplicate(true)
	var refused: Dictionary=INV.stage(world,[_grant(EVENT_SOLVENT,2)],{"kind":"twilight_debug_catalog"})
	check(not refused.get("ok",true) and refused.get("error")==RETIRED.REASON and world.inventory==before
			and ref_for(EVENT_SOLVENT).is_empty(),"the supplier refuses the excluded event solvent")
	# One held since before the exclusion cannot arm a dissolve either.
	var held: String=str(definition.get("native_record",{}).get("name",""))
	world.inventory[held]=1
	check(not held.is_empty() and SERVICE.solvent_from_reference(world,held).is_empty() and quantity(held)==1,
			"an event solvent held earlier stays owned and unusable")
	world.inventory.erase(held)

func _check_expired() -> void:
	var previous: bool=DROPS.rotate_ended_dates
	DROPS.rotate_ended_dates=false
	for id: int in [117534]:
		var reference: String=ref_for(id)
		var current: int=quantity(reference)
		var previous_file: String=FileAccess.get_sha256(world.save_path())
		await bag_use(reference)
		check(current==1 and quantity(reference)==current and hud.lineage_inventory_ui._solvent_reference.is_empty()
				and DROPS.deadline_problem(world.source_item_definition(id).native_record)==EXPIRED_REASON
				and hud.message_label.text==REFUSAL.item(EXPIRED_REASON) and previous_file==FileAccess.get_sha256(world.save_path()),
				"strict source date refuses the dated solvent without debit #%d: %s" % [id,hud.message_label.text])
	DROPS.rotate_ended_dates=previous

## Shops now issue receipted stacks. A save from before that holds the same
## units as a plain count without a physical stack.
func _make_plain(normal: String) -> bool:
	var saved: Dictionary=disk()
	var uid: String=ref_for(183).get_slice("@@@",1)
	if not check(not uid.is_empty() and saved.get("item_instances",{}).erase(uid) and int(saved.inventory.get(normal,0))==2
			and WRITER.write(world.save_path(),saved)==OK,"prepare the old plain solvent count"):return false
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	return check(ref_for(183).is_empty() and STACK.plain_balance_remaining(world,normal)==2,"the old save keeps its plain count")

func _check_mixed_legacy_adoption(normal: String) -> void:
	if not _make_plain(normal):return
	if not check(INV.commit(world,[_grant(183,2)],{"kind":"twilight_debug_catalog"}),
			"a physical normal solvent joins the old plain balance"):return
	var original: String=ref_for(183)
	var legacy_count: int=STACK.plain_balance_remaining(world,normal)
	var total: int=int(world.inventory.get(normal,0))
	if not check(not original.is_empty() and legacy_count==2 and total==4 and quantity(original)==2,
			"only the two unreceipted units form the remainder"):return
	world._set_item_locked(original,true)
	var named: Dictionary=world._catalog_item_from_source_id("m523:item:183")
	var adopted: Dictionary=STACK.adopt_plain_balance(world,normal,named)
	var new_uid: String=str(adopted.get("id",""))
	if not check(adopted.get("ok",false) and new_uid!=original.get_slice("@@@",1)
			and STACK.proof(world,new_uid).get("remaining")==2 and quantity(original)==2
			and int(world.inventory.get(normal,0))==total,"adoption keeps the original receipt and issues only the exact remainder"):return
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	check(STACK.proof(world,new_uid).get("remaining")==2 and quantity(original)==2
			and int(world.inventory.get(normal,0))==total and world._item_locked(normal,original.get_slice("@@@",1)),
			"both physical identities, the lock and the total survive reload")
