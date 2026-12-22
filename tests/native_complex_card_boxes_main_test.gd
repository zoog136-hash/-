extends "res://tests/native_exact_card_choice_main_test.gd"
## With --runtime, boot Main with the installed 523 tables, UI and images.
## All writes go to the test's disposable Godot profile.
const DROP = preload("res://scripts/loot/patch523_monster_drops.gd")
const HERO := 164643
const COLLECTION := 165633
const POTION := 160463
const CARD_ITEM := 158283
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
var world: Node
var picked: Array = []

func run() -> void:
	var proposal := {"select_max_count":2,"selection_groups":[{"id":143},{"id":153}],"choices":[
		{"source_entity_id":753,"source_choice_group":143}, {"source_entity_id":763,"source_choice_group":143},
		{"source_entity_id":873,"source_choice_group":153}]}
	ck(STACK._match_original_choices(proposal,{873:true,763:true}).size()==2, "one choice per original group in any order")
	for invalid: Dictionary in [{753:true}, {753:true,763:true}, {753:true,999:true}, {753:true,763:true,873:true}]:
		ck(STACK._match_original_choices(proposal,invalid).is_empty(), "partial, duplicate group or foreign selection refused")
	if "--runtime" in OS.get_cmdline_user_args():
		if ck(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists("user://twilight_v20_save.json"),"disposable profile"):
			await _actual_main()
	print("COMPLEX_CARD_BOXES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"paid_boxes":picked}, "--runtime" in OS.get_cmdline_user_args(), "paid complex card boxes in the original inventory on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func _actual_main() -> void:
	if not ck(SRC.identity().get("source_sha256")==SRC.SOURCE_SHA and IMG.selection_status().get("ready",false),"verified installed source definitions and image pack"):return
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if ck(QA.enter_game(world,"기사"),"real Main enters normally with the original pack"):
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		world._clear_monsters()
		world._clear_drops()
		world.inventory={}
		world.item_instances={}
		world.hp=world._effective_max_hp()
		world.level=85
		await process_frame
		await _hero_case()
		await _removed_collection_case()
	world.queue_free()
	await process_frame
	await process_frame

func _proof(id: int) -> Dictionary:
	for uid: String in world.item_instances:
		var entry: Dictionary=world.item_instances[uid]
		if int(entry.get(STACK.RECEIPT,{}).get("item_class_id",0))!=id:continue
		var original: Dictionary=STACK.proof(world,uid)
		if not original.is_empty():return {"uid":uid,"remaining":original.remaining,"name":entry.name,"origin":original.receipt.origin}
	return {}

func _amount(id: int) -> int:
	var definition: Dictionary=world.source_item_definition(id)
	var name: String=str(definition.get("native_record",{}).get("name",""))
	return int(world.inventory.get(name,0))

func _issue(id: int, amount: int) -> bool:
	return ck(INV.commit(world,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"issue exact physical stack #"+str(id))

func _bag_action(id: int) -> void:
	var proof: Dictionary=_proof(id)
	if not ck(not proof.is_empty(),"exact held item #"+str(id)):return
	var hud: Node=world.hud
	hud.original_main_ui_controller.close_item_tooltip()
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await process_frame
	if not ck(hud.original_inventory_is_open(),"installed original inventory opens"):return
	var reference: String=proof.name+"@@@"+proof.uid
	var inventory: RefCounted=hud.original_main_ui_controller._inventory_view
	var control: Control=inventory._hits.get(reference,{}).get("control")
	if not ck(is_instance_valid(control) and hud.original_inventory_hit_at(point(control)).get("reference")==reference,"own physical slot receives a real touch"):return
	hud.pointer_transfer.reset_tap_history()
	hud.lineage_inventory_ui.disarm_item_action()
	tap(point(control))
	ck(hud.lineage_inventory_ui.item_action_label(reference)=="사용","first touch arms exact stack")
	tap(point(control))
	await process_frame

func _open(id: int) -> Control:
	await _bag_action(id)
	var dialog: Control=world.hud.get_meta("patch523_reward_choice") if world.hud.has_meta("patch523_reward_choice") else null
	var model: RefCounted=world.hud.original_main_ui_controller.feature_window("reward_select")
	if not ck(is_instance_valid(dialog) and model!=null and model.is_open() and not dialog.visible,"original RewardSelectBoxScene opens for #"+str(id)+" · "+world.hud.message_label.text.left(100)):
		return null
	return dialog

func _model() -> RefCounted:
	return world.hud.original_main_ui_controller.feature_window("reward_select")

func _icons(dialog: Control, id: int, expected: int) -> void:
	var rows: Array=dialog.original_rows()
	var images: Dictionary=dialog.choices.get_meta("source523_reward_item_images",{})
	var box: Dictionary=dialog.box_info()
	ck(box.get("item_class_id")==id and rows.size()==expected and dialog.choices.item_count==expected,"exact input and option count")
	ck(_model().last_result.get("filled",{}).get("pictures",0)==expected+1,"every original icon is bound in the live window")
	var unusable: Array=[]
	for index: int in range(rows.size()):
		var row: Dictionary=rows[index]
		var input: Dictionary=SRC.row("ItemClass",row.item_class_id)
		var edge: Dictionary=SRC.row("ComplexRewardEntity",row.entity_id)
		var reward: Dictionary=SRC.row("Reward",int(edge.get("RewardID",0)))
		var icon: Dictionary=images.get(index,{})
		ck(reward.get("RewardClassID")==row.item_class_id and int(dialog.choices.get_item_metadata(index))==row.entity_id
			and icon.get("provenance",{}).get("icon_id")==input.get("IconID") and icon.get("original_bytes_unchanged")==true
			and dialog.choices.get_item_icon(index) is Texture2D,"actual original item, icon and source entity at row %d" % index)
		var choice: Dictionary=dialog.pending.choices[index]
		var exact: Dictionary=choice.get("exact_choice_card",{})
		if not exact.is_empty():
			if STACK.card_binding(world,exact.card_kind,exact.card_id).is_empty():unusable.append(row.item_class_id)
		else:
			var definition: Dictionary=world.source_item_definition(row.item_class_id)
			var supplied: Dictionary=DROP.variant_item(definition.get("native_record",{}),choice.bless_raw)
			var kind: String=STACK.profile(supplied).get("kind","")
			if kind!=("card" if choice.has("source_choice_label") else "bag"):unusable.append(row.item_class_id)
	ck(unusable.is_empty(),"all displayed outcomes have real owners: "+str(unusable))

func _visible_marks() -> Array:
	var out: Array=[]
	var model: RefCounted=_model()
	for i: int in range(model._marks.size()):
		var binding: Array=model._marks[i]
		if binding.is_empty():continue
		var node: Node2D=binding[0].source_nodes.get(binding[1])
		if is_instance_valid(node) and node.visible:out.append(model._rows[i].entity_id)
	return out

func _pick(entity_id: int) -> bool:
	var model: RefCounted=_model()
	var index: int=-1
	for i: int in range(model._rows.size()):
		if model._rows[i].entity_id==entity_id:index=i;break
	if not ck(index>=0 and is_instance_valid(row_btn(model,index)),"the source entity has a mounted row"):return false
	var target: Control=row_btn(model,index)
	for attempt: int in range(8):
		if model._row_buttons[index]._hit_viewport(point(target)):break
		var start: Vector2=Vector2.INF
		for button: Node in model._row_buttons:
			var center: Vector2=point(button._input_area)
			if button._hit_viewport(center):start=center
		if not start.is_finite():break
		var step: Vector2=Vector2(0,signf(start.y-point(target).y)*maxf(1.0,absf(target.get_global_transform_with_canvas().get_scale().y)*target.size.y/4.0))
		var press:=InputEventScreenTouch.new()
		press.index=14;press.pressed=true;press.position=start
		root.push_input(press,true)
		for j: int in range(1,9):
			var drag:=InputEventScreenDrag.new()
			drag.index=14;drag.position=start+step*j;drag.relative=step;drag.screen_relative=step
			root.push_input(drag,true)
		var release:=InputEventScreenTouch.new()
		release.index=14;release.position=start+step*8
		root.push_input(release,true)
	if not ck(model._row_buttons[index]._hit_viewport(point(target)),"the target is reachable by a real original row swipe"):return false
	tap(point(target))
	return ck(model.chosen==index,"real touch selects source entity #"+str(entity_id))

func _press(label: String) -> void:
	var button: Control=native_btn(_model(),label)
	if ck(is_instance_valid(button),"original "+label+" touch control"):tap(point(button))
	await process_frame

func _save_hash() -> String:
	return FileAccess.get_sha256(world.save_path())

## Card grants are proved by the collection itself: non-quest grants keep no
## receipt row (user decision 2026-12-08). _card_mark() records the baseline;
## _card_count() is every held copy; _last_card() names the one original card
## that gained copies since the mark.
var _card_baseline: Dictionary = {}
func _card_mark() -> int:
	_card_baseline=world.card_draw_fusion.export_state()
	return _card_count()

func _card_count() -> int:
	var state: Dictionary=world.card_draw_fusion.export_state();var total: int=0
	for category: Variant in state.get("owned",{}):
		for identity: Variant in state.owned[category]:total+=CARD_GAIN.total(state,category,identity)
		for identity: Variant in state.get("spare",{}).get(category,{}):
			if not state.owned[category].has(identity):total+=CARD_GAIN.total(state,category,identity)
	return total

func _last_card() -> Dictionary:
	var gained: Array=CARD_GAIN.between(_card_baseline,world.card_draw_fusion.export_state()).filter(func(row: Array)->bool:return row[2]>0)
	return {"card_id":CARD_GAIN.source_card_id(gained[0][1])} if gained.size()==1 else {}

func _hero_case() -> void:
	if not _issue(HERO,3):return
	var before: String=_save_hash()
	var cards: int=_card_mark()
	var uid: String=_proof(HERO).get("uid","")
	var rng: int=world.rng.state
	var dialog: Control=await _open(HERO)
	if dialog==null:return
	_icons(dialog,HERO,29)
	ck(dialog.pending.select_max_count==1 and dialog.selection_hint().contains("×140"),"29 choices plus the original guaranteed 140 potions")
	if not _pick(463):return
	await _press("Btn_Cancel")
	ck(_amount(HERO)==3 and _save_hash()==before and _card_count()==cards,"cancelling the real hero selection preserves file and outputs")
	dialog=await _open(HERO)
	if dialog==null:return
	for invalid: Array in [[], [463,463], [463,743], [999999], [463,999999]]:
		ck(not world.consumable_service.claim_owned_original_selection(dialog.pending.original_item,dialog.pending.ownership_request,invalid).get("ok",false)
			and _save_hash()==before and _amount(HERO)==3,"missing, duplicate, second or foreign choice cannot write a save: "+str(invalid))
	ck(not _model()._ready_to_claim(),"the real confirm button is gated before a choice")
	if not _pick(743) or not _pick(463):return
	ck(_model()._ready_to_claim() and _visible_marks()==[463],"a replacement moves the one original selection mark")
	var owned: Dictionary=_proof(HERO)
	denied={}
	world.equipment_collections.test_save_writer=save_denied
	await _press("Btn_OK")
	world.equipment_collections.test_save_writer=Callable()
	ck(not denied.is_empty() and _proof(HERO)==owned and _amount(HERO)==3 and _amount(POTION)==0 and _proof(CARD_ITEM).is_empty()
		and _card_count()==cards and world.rng.state==rng and _save_hash()==before,"failed save keeps parent, both outputs, collection, RNG and bytes")
	await _press("Btn_Cancel")
	world._load_game(true)
	await process_frame
	dialog=await _open(HERO)
	if dialog==null or not _pick(463):return
	var strict: bool=DROP.rotate_ended_dates
	DROP.rotate_ended_dates=false
	await _press("Btn_OK")
	DROP.rotate_ended_dates=strict
	ck(_amount(HERO)==3 and _amount(POTION)==0 and _save_hash()==before and _card_count()==cards,"strict expiry on the guaranteed reward refuses the entire hero payout")
	await _press("Btn_OK")
	ck(_amount(HERO)==2 and _amount(POTION)==140 and _proof(CARD_ITEM).get("remaining")==1 and _card_count()==cards,
		"one hero box yields the 140 potions and the exact physical non-test card")
	await _bag_action(CARD_ITEM)
	ck(_proof(CARD_ITEM).is_empty() and _last_card().get("card_id")==12753 and _card_count()==cards+1,"the physical reward's own bag use registers the original card")
	_card_baseline=world.card_draw_fusion.export_state() # name the next card (103) alone
	var card: Dictionary=STACK.card_binding(world,"변신",103)
	var identity: String=world.card_draw_fusion.card_id(card)
	var spare: int=int(world.card_draw_fusion.spare["변신"].get(identity,0))
	var was_owned: bool=bool(world.card_draw_fusion.owned["변신"].get(identity,false))
	for n: int in range(2):
		dialog=await _open(HERO)
		if dialog==null or not _pick(743):return
		var stale: Dictionary=dialog.pending.duplicate(true)
		await _press("Btn_OK")
		ck(_amount(HERO)==1-n and _amount(POTION)==280+140*n and _last_card().get("card_id")==103
			and _proof(1035).is_empty(),
			"one selected source TestItem represents the collection card without issuing a test item")
		before=_save_hash()
		ck(not world.consumable_service.claim_owned_original_selection(stale.original_item,stale.ownership_request,743).get("ok",false)
			and _save_hash()==before,"stale re-confirmation cannot take a further unit")
	ck(_card_count()==cards+3 and int(world.card_draw_fusion.spare["변신"].get(identity,0))==spare+(2 if was_owned else 1)
		and world.rng.state==rng,"an already-owned card becomes a duplicate from one paid box with no RNG")
	world._load_game(true)
	await process_frame
	ck(_amount(HERO)==0 and _amount(POTION)==420 and _last_card().get("card_id")==103,"hero outputs and spent stack survive reconnect")
	picked.append(HERO)

## Box #165633 carries an original deletion date (2020), so it left the game
## with the dated items (user decision 2026-12-08, docs/ITEMS523_REMOVAL.md):
## no new one is granted, and one kept in an old bag cannot be opened.
## Its two-group choice rule stays covered by _match_original_choices in run().
func _removed_collection_case() -> void:
	var raw: Dictionary=SRC.row("ItemClass",COLLECTION)
	var text: String=str(SRC.row("DescData_Korean",int(raw.get("IdentifiedDescID",0))).get("Description",""))
	ck(raw.get("ID")==COLLECTION and text.contains("삭제 예정일 : 2020년 10월 28일"),"the original text carries the 2020 deletion date")
	ck(RETIRED.REMOVED.item(COLLECTION) and RETIRED.item(COLLECTION) and not RETIRED.MARKET.exempt(COLLECTION),"the dated-removal list names the box and no original offer sells it")
	ck(not RETIRED.item(HERO),"the undated hero box is not removed")
	var before: String=_save_hash()
	var bag: Dictionary=world.inventory.duplicate(true)
	var held: Dictionary=world.item_instances.duplicate(true)
	var grants: Array=[{"item_class_id":COLLECTION,"amount":1,"bless_raw":1,"enchant":0}]
	var origin: Dictionary={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
	ck(INV.stage(world,grants,origin).get("error","")==RETIRED.REASON and not INV.commit(world,grants,origin),"a new box is refused by the removal rule")
	ck(world.inventory==bag and world.item_instances==held and _save_hash()==before,"the refused grant changes neither bag nor file")
	await _kept_removed_box()

## A box from before the removal: the same physical form as a granted stack.
func _kept_removed_box() -> void:
	var record: Dictionary=DROP.variant_item(DROP.definition_id(str(COLLECTION)).get("native_record",{}),1)
	var kept: Dictionary=STACK._stage_proven_grant(record,1,world.item_instances,false)
	if not ck(kept.get("ok",false),"fixture: the physical form of an old stack"):return
	world.item_instances=kept.item_instances
	world.inventory[str(record.name)]=1
	ck(world._save_game(true)==OK,"an old bag with the box saves")
	world._load_game(true)
	await process_frame
	var owned: Dictionary=_proof(COLLECTION)
	ck(owned.get("remaining")==1 and _amount(COLLECTION)==1,"loading keeps the box already held")
	var before: String=_save_hash()
	var cards: int=_card_count()
	world.hud.message_label.text=""
	await world._activate_inventory_input(str(owned.name)+"@@@"+str(owned.uid))
	ck(world.hud.message_label.text==RETIRED.REASON and not world.hud.has_meta("patch523_reward_choice"),"using it shows the removal sentence and opens no chooser")
	ck(_proof(COLLECTION)==owned and _amount(COLLECTION)==1 and _card_count()==cards and _save_hash()==before,"the kept box, the cards and the file are unchanged")
