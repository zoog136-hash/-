extends SceneTree
## 사용자 보고 2026-12-07 (Android 523.1290) "각성서 조각 제작도 대체 재료
## 등록안돼". Actual Main at the phone's 2408x1080 with the private 523 pack,
## the original 제작 window (ProductionScene) driven by touches:
##   - the bag holds only skill books picked up from the floor (several
##     different 각성서 조각 alternatives, 1-2 each, plus a book the recipe
##     does not take), none of the base material;
##   - 각성서 조각 (#38064): the material cell shows a held book as registered
##     (보유/필요 1/1) and 제 작 is enabled;
##   - a 교체 tap steps to the OTHER held book (it walked the ~120-row list
##     into unowned books before: 0/1, 제 작 disabled), a second tap comes
##     back; with one held book the tap keeps it;
##   - 제 작 + 확인 by touch crafts and spends the shown held book;
##   - every 각성서 조각 recipe and a sample of every other recipe with an
##     alternative slot registers a held alternative on its own.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const ACQUIRE=preload("res://scripts/loot/source523_ground_acquisition.gd")
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const FRAGMENT="patch523:38064"
const FRAGMENT10="patch523:38074"
const NOT_A_MATERIAL: int=841 ## [전체-10단계] 마법서 (디스인티그레이트): not a 각성서 조각 input
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var w: Node

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_SUBSTITUTE_TOUCH_FAIL ",label)
	return ok

func frames(count: int=2) -> void:
	for _i: int in count:await process_frame

func _run() -> void:
	# Pure rule: held candidates are the ones the bag holds in the needed amount.
	var bag_owner: Dictionary={"a · 원본#1":2,"b · 원본#2":1}
	var candidates: Array=[{"item":"z · 원본#9","quantity":1},{"item":"a · 원본#1","quantity":1},{"item":"b · 원본#2","quantity":1}]
	var holder: RefCounted=BagHolder.new(); holder.inventory=bag_owner
	ck(WINDOW.held_candidates(holder,candidates,1)==[1,2],"held candidates: only the held rows (%s)" % str(WINDOW.held_candidates(holder,candidates,1)))
	ck(WINDOW.held_candidates(holder,candidates,2)==[1],"held candidates follow the craft count")
	if not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args():
		root.size=Vector2i(2408,1080)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.set_process(false);w.save_timer=-100000
		ck(QA.enter_game(w),"Main class selection")
		await frames(4)
		for _i: int in range(900):
			if w.patch523_equipment.recipes.size()>100:break
			await process_frame
		w.field_population.set_process(false);w.player.set_physics_process(false);w.player.auto_enabled=false
		w._clear_monsters();w._clear_drops()
		await _pack()
		if is_instance_valid(w):w.queue_free()
		await frames()
	print("CRAFT_SUBSTITUTE_TOUCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_checked":not SOURCE.not_installed(),"evidence":evidence}, not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args(), "substitute slot touches in the original 제작 window")))
	quit(0 if failures.is_empty() else 1)

class BagHolder extends RefCounted:
	var inventory: Dictionary={}

## --- Floor pickups (the real drop -> floor -> pickup path) -------------------

func record(id: int) -> Dictionary:
	return D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)

func admit_droppers(id: int) -> void:
	var count: int=0
	for row: Dictionary in SOURCE.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary=SOURCE.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty():continue
		D._current_source_document({"source_input_identity":SOURCE.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		count+=1
		if count>=8:break

func floor_entry(id: int) -> Dictionary:
	admit_droppers(id)
	var document: Dictionary=D.data()
	var item: Dictionary=record(id)
	if item.is_empty():return {}
	item["source_m_item_id"]=id;item["bless_state"]="normal"
	for npc_key: Variant in document.get("drops",{}):
		for row: Variant in document.drops[npc_key]:
			if not row is Dictionary or int(row.get("ItemClassID",0))!=id or int(row.get("Bless",0))!=1 or int(row.get("RequiredQuestID",-1))!=0:continue
			var proof: Dictionary={"source_snapshot":"patch523","source_npc_id":int(npc_key),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[row.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			var candidate: Dictionary=item.duplicate(true);candidate["source_m_drop_proof"]=proof
			if ACQUIRE._proof_problem(candidate,proof,1).is_empty():
				return {"item_name":str(item.name),"quantity":1,"item_record":candidate,"source_m_drop_proof":proof}
	return {}

func pick_up(entry: Dictionary) -> bool:
	for attempt: int in range(3):
		var spawned: Button=w._spawn_ground_drop(str(entry.item_name),w.player.global_position,1,"",D.ground_metadata(entry))
		if not is_instance_valid(spawned):continue
		var id: String=str(spawned.get_meta("id"))
		var view: Button=null
		for _step: int in range(80):
			await process_frame
			view=w.ground_loot.views.get(id)
			if is_instance_valid(view) and Time.get_ticks_msec()-int(view.get("visible_since"))>=w.ground_loot.MIN_VISIBLE_MS+20:break
			await create_timer(0.05).timeout
		var floor: Dictionary=w.ground_loot.records.get(id,{})
		if not is_instance_valid(view) or floor.is_empty():continue
		w.player.global_position=Vector2(float(floor.position[0]),float(floor.position[1]))
		view.pressed.emit()
		w.loot_pickup.pickup_button.pressed.emit()
		if not w.ground_loot.records.has(id):return true
	return false

func held(id: int) -> int:
	return int(w.inventory.get(str(record(id).get("name","")),0))

## --- Touches -----------------------------------------------------------------

func tap(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0;event.position=at;event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames(4)

## The visible original button whose activation calls `method` (on `owner`).
func button_for(node: Node, method: String, owner: Object=null) -> Node:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():return null
	var activation: Variant=node.get("_activation")
	if activation is Callable and (activation as Callable).is_valid() and (activation as Callable).get_method()==method and (owner==null or (activation as Callable).get_object()==owner):
		var area: Variant=node.get("_input_area")
		if area is Control and is_instance_valid(area):return node
	for child: Node in node.get_children():
		var found: Node=button_for(child,method,owner)
		if found!=null:return found
	return null

func tap_button(method: String, owner: Object=null) -> bool:
	var button: Node=button_for(root,method,owner)
	if button==null:return false
	var area: Control=button.get("_input_area")
	await tap(area.get_global_transform_with_canvas()*(area.size*0.5))
	return true

## 확 인 of 제작 결과 by touch: it covers the 제작 window, so a player closes it
## before the next craft. It opens when the original progress bar has ended.
func close_result(controller: Object) -> void:
	var until: int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and not controller.feature_window_is_open("craft_result"):await process_frame
	var result: RefCounted=controller.feature_window("craft_result")
	if not ck(result!=null and result.is_open(),"제작 결과 is shown"):return
	await preload("res://tests/support/touch_calm.gd").wait(self)
	ck(await tap_button("_close_requested",result) and not result.is_open(),"제작 결과 is closed by touch")
	await preload("res://tests/support/touch_calm.gd").wait(self)

## The window's material cell of the alternative slot (what the phone shows).
func slot_cell(window: RefCounted) -> Dictionary:
	var rows: Array[Dictionary]=window._material_rows(w,w._craft_quote(window.selected(),window.count()))
	for row: Dictionary in rows:
		if row.has("slot"):return row
	return {}

func shown_button_state(window: RefCounted) -> bool:
	return bool(window.last_result.get("quote_ok",false))

## --- The pack scenario --------------------------------------------------------

func _pack() -> void:
	w.gold=2000000000
	w.level=85
	var recipes: Dictionary=w.patch523_equipment.recipes
	if not ck(recipes.has(FRAGMENT) and recipes.has(FRAGMENT10),"the 각성서 조각 recipes are compiled"):return
	w.inventory={};w.item_instances={}
	ck(w._save_game(true)==OK,"clean bag save")
	# Two different held alternatives of #38064 (floor drops), 1 and 2 of them.
	var books: Array=recipes[FRAGMENT].material_slots[0].candidates
	var picked: Array[Dictionary]=[]
	for index: int in range(1,books.size()):
		# Two books apart in the list (an unowned row between them).
		if not picked.is_empty() and index<int(picked[0].index)+3:continue
		var id: int=int(str(books[index].source_id))
		var entry: Dictionary=floor_entry(id)
		if entry.is_empty():continue
		picked.append({"id":id,"entry":entry,"index":index})
		if picked.size()==2:break
	if not ck(picked.size()==2,"two 각성서 조각 alternatives drop from original monsters"):return
	evidence["held_books"]=picked.map(func(p: Dictionary) -> String: return str(record(p.id).name))
	ck(await pick_up(picked[0].entry),"floor pickup of "+str(picked[0].id))
	for _i: int in range(2):ck(await pick_up(picked[1].entry),"floor pickup of "+str(picked[1].id))
	var other: Dictionary=floor_entry(NOT_A_MATERIAL)
	if not other.is_empty():ck(await pick_up(other),"floor pickup of a book the recipe does not take")
	w._refresh_inventory_hud(true)
	ck(held(picked[0].id)==1 and held(picked[1].id)==2,"bag holds 1 + 2 of the two books (%d, %d)" % [held(picked[0].id),held(picked[1].id)])
	ck(int(w.inventory.get(str(books[0].item),0))==0,"the base material is not held")
	# The real window.
	var hud: Node=w.hud
	var controller: Variant=hud.get("original_main_ui_controller")
	for _wait: int in range(120):
		if is_instance_valid(controller):break
		await frames(1)
		controller=hud.get("original_main_ui_controller")
	if not ck(is_instance_valid(controller),"the private original UI is bound"):return
	if not ck(hud._open_original_production(),"the original 제작 window opens"):return
	await frames(3)
	var window: RefCounted=controller.production_window()
	ck(window.select_recipe(FRAGMENT).get("ok",false) and window.selected()==FRAGMENT,"the 각성서 조각 recipe detail is shown")
	await frames(2)
	var cell: Dictionary=slot_cell(window)
	var held_ids: Array=[str(picked[0].id),str(picked[1].id)]
	ck(bool(cell.get("picked",false)) and str(cell.get("source_id","")) in held_ids and int(cell.available)>=int(cell.required),"the cell shows a held book as registered (%s %s/%s)" % [str(cell.get("item","")),str(cell.get("available","")),str(cell.get("required",""))])
	ck(shown_button_state(window),"제 작 is enabled ("+str(w._craft_quote(FRAGMENT,1).get("reason",""))+")")
	var first: String=str(cell.get("source_id",""))
	# 교체 by touch: the other held book, then back.
	ck(await tap_button("_replace",window),"교체 is on screen and tapped")
	cell=slot_cell(window)
	var second: String=str(cell.get("source_id",""))
	ck(second in held_ids and second!=first and bool(cell.get("picked",false)) and int(cell.available)>=int(cell.required),"교체 steps to the other held book (%s -> %s %s/%s)" % [first,second,str(cell.get("available","")),str(cell.get("required",""))])
	ck(shown_button_state(window),"제 작 stays enabled after 교체")
	ck(await tap_button("_replace",window),"교체 tapped again")
	ck(str(slot_cell(window).get("source_id",""))==first,"a second 교체 comes back to the first held book")
	ck(await tap_button("_replace",window),"교체 tapped a third time")
	var chosen: String=str(slot_cell(window).get("source_id",""))
	ck(chosen==second,"the cycle stays on held books")
	# 제 작 + 확인 by touch spends the shown held book.
	var before: int=held(int(chosen))
	var fragments: int=held(98454)
	var log_size: int=w.crafting_log.size()
	ck(await tap_button("_craft_requested",window),"제 작 tapped")
	await frames(3)
	ck(await tap_button("_accept"),"the original 제작 확인 dialog is confirmed by touch")
	await frames(4)
	if ck(w.crafting_log.size()==log_size+1,"the craft is committed"):
		ck(held(int(chosen))==before-1,"the registered held book is spent (%d -> %d)" % [before,held(int(chosen))])
		ck(held(98454)==fragments+1,"각성서 조각 +1 (%d -> %d)" % [fragments,held(98454)])
	await close_result(controller)
	# One held book left: 교체 shows the next substitute row, the next tap
	# comes straight back to the held book (not ~120 taps).
	var remaining: Array=held_ids.filter(func(i: String) -> bool: return held(int(i))>0)
	if remaining.size()==2:
		# A second craft by touch spends one of the two.
		window.select_recipe(FRAGMENT)
		await frames(2)
		var crafts: int=w.crafting_log.size()
		await tap_button("_craft_requested",window)
		await frames(3)
		await tap_button("_accept")
		await frames(4)
		ck(w.crafting_log.size()==crafts+1,"a second craft by touch is committed")
		await close_result(controller)
		remaining=held_ids.filter(func(i: String) -> bool: return held(int(i))>0)
	window.select_recipe(FRAGMENT)
	await frames(2)
	if ck(remaining.size()==1,"one held book left (%s)" % str(remaining)):
		ck(str(slot_cell(window).get("source_id",""))==remaining[0],"the remaining held book is registered")
		# With one held book a 교체 tap keeps it registered (header above):
		# since 2026-12-08 (510c49e, phone "기술서 (쇼크 스턴) 0/1") an
		# unpayable manual choice yields to the held candidate, so the cell
		# never shows an unowned 0/1 row while a held book could pay.
		await tap_button("_replace",window)
		ck(str(slot_cell(window).get("source_id",""))==remaining[0] and shown_button_state(window),"with one held book 교체 keeps it registered, 제 작 enabled")
		await tap_button("_replace",window)
		ck(str(slot_cell(window).get("source_id",""))==remaining[0] and shown_button_state(window),"a second 교체 still shows the held book, 제 작 enabled")
	hud._close_workspace()
	await frames(2)
	_rules()

## Every 각성서 조각 recipe and a sample of the other recipes with an
## alternative slot: one held alternative alone is registered by the quote.
func _rules() -> void:
	var recipes: Dictionary=w.patch523_equipment.recipes
	var kept_inventory: Dictionary=w.inventory
	var kept_instances: Dictionary=w.item_instances
	# Nothing else held: the bag is only what each case grants.
	var base_inventory: Dictionary={}
	var base_instances: Dictionary={}
	var alternative_recipes: Array[String]=[]
	for id: String in recipes:
		for slot: Dictionary in recipes[id].get("material_slots",[]):
			if (slot.candidates as Array).size()>=2:
				alternative_recipes.append(id)
				break
	alternative_recipes.sort()
	evidence["alternative_recipes"]=alternative_recipes.size()
	var tried: int=0
	var registered: int=0
	var blocked: Array=[]
	var step: int=maxi(1,alternative_recipes.size()/40)
	for n: int in range(0,alternative_recipes.size(),step):
		var id: String=alternative_recipes[n]
		if id in [FRAGMENT,FRAGMENT10]:continue
		_try_alternative(id,base_inventory,base_instances,blocked)
	for id: String in [FRAGMENT,FRAGMENT10]:
		var candidates: Array=recipes[id].material_slots[0].candidates
		for index: int in range(1,candidates.size(),9):
			_try_alternative(id,base_inventory,base_instances,blocked,index)
	for entry: Dictionary in blocked:
		tried+=1
		if entry.ok:registered+=1
	evidence["alternatives_tried"]=tried
	var misses: Array=blocked.filter(func(e: Dictionary) -> bool: return not e.ok)
	evidence["alternatives_missed"]=misses.slice(0,10)
	ck(tried>=40 and registered==tried,"each held alternative alone is registered (%d/%d)" % [registered,tried])
	w.inventory=kept_inventory;w.item_instances=kept_instances

func _try_alternative(id: String, base_inventory: Dictionary, base_instances: Dictionary, out: Array, index: int=-1) -> void:
	var recipe: Dictionary=w.patch523_equipment.recipes[id]
	var slot: Dictionary={}
	for candidate_slot: Dictionary in recipe.material_slots:
		if (candidate_slot.candidates as Array).size()>=2:slot=candidate_slot;break
	var candidates: Array=slot.candidates
	var pick: int=index if index>0 else candidates.size()-1
	var material: Dictionary=candidates[pick]
	if material.get("physical",true) or material.get("wallet",false) or int(material.get("level",0))!=0:return
	# Hold every other slot's base material and the chosen alternative.
	var grants: Array=[]
	for other: Dictionary in recipe.material_slots:
		var row: Dictionary=material if other==slot else other.candidates[0]
		if row.get("wallet",false):continue
		if row.get("physical",true) or int(row.get("level",0))!=0:return
		grants.append({"item_class_id":int(str(row.source_id)),"amount":int(row.quantity),"bless_raw":int(row.get("bless_code",1)),"enchant":0})
	w.inventory=base_inventory;w.item_instances=base_instances
	var staged: Dictionary=ITEMS.stage(w,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not staged.get("ok",false):return
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
	w.patch523_material_choices.erase(id)
	# "Held alone": an 아데나 (wallet) candidate of the same slot is held too
	# while the fixture keeps 2,000,000,000 아데나 (patch523:122354 slot 3:
	# 아데나 250,000,000 or 드래곤의 다이아몬드 ×1000), and the quote then rightly
	# takes that earlier candidate. Keep the purse just below it.
	var kept_gold: int=w.gold
	for other_candidate: Dictionary in candidates:
		if other_candidate!=material and other_candidate.get("wallet",false) and str(other_candidate.get("source_id",""))=="26":
			w.gold=mini(w.gold,int(other_candidate.quantity)-1)
	var quote: Dictionary=w._craft_quote(id,1)
	w.gold=kept_gold
	var choice: int=int(quote.get("material_choices",{}).get(str(int(slot.slot_index)),-1))
	out.append({"recipe":id,"item":str(material.item),"ok":choice==int(material.row_id),"reason":str(quote.get("reason",""))})
