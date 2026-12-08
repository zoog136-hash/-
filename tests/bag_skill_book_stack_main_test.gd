extends SceneTree
## 사용자 보고 2026-12-07 (Android 523.1290, bag screenshot) "아이템
## 안겹쳐지는건 여전히 있고" + "127 / 104". The cells of the screenshot are
## original skill books: the gold book is IconID 291 (58 different 마법서
## rows: 이럽션, 파이어 볼, 콘 오브 콜드 ...) and the dark book with the blue
## crystal is IconID 66484 (사신의 서, 39 rows). Actual Main at 2408x1080 with
## the private 523 pack:
##   - the same book (#125673 기술서 (블로우 어택)) picked up from two
##     different monsters, opened from its box, granted by the shop/quest
##     supplier and granted as a recipe output lands in ONE bag cell;
##   - an old save holding one receipted stack per grant folds into one cell
##     on load;
##   - two different books sharing one icon (#270 마법서 (이럽션) and #283
##     마법서 (파이어 볼)) stay two cells (different items, as in the original);
##   - the slot readout is no longer over a made-up 104 (original
##     MaxExtendableInventorySlotCount).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const ACQUIRE=preload("res://scripts/loot/source523_ground_acquisition.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const BOOK: int=125673 ## [리부트][기술-3단계] 기술서 (블로우 어택): dropped and in box #135132
const BOOK_BOX: int=135132 ## 기술서 상자(블로우 어택)(각인)
const ERUPTION: int=270 ## [전체-7단계] 마법서 (이럽션), IconID 291
const FIRE_BALL: int=283 ## [전체-4단계] 마법서 (파이어 볼), IconID 291
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var w: Node

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BAG_SKILL_BOOK_STACK_FAIL ",label)
	return ok

func frames(count: int=2) -> void:
	for _i: int in count:await process_frame

func _run() -> void:
	if not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args():
		root.size=Vector2i(2408,1080)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.set_process(false);w.save_timer=-100000
		ck(QA.enter_game(w),"Main class selection")
		await frames(4)
		w.field_population.set_process(false);w.player.set_physics_process(false);w.player.auto_enabled=false
		w._clear_monsters();w._clear_drops()
		await _pack()
		if is_instance_valid(w):w.queue_free()
		await frames()
	print("BAG_SKILL_BOOK_STACK_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"pack_checked":not SOURCE.not_installed(),"evidence":evidence}, not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args(), "skill book stacks in the bag on actual Main")))
	quit(0 if failures.is_empty() else 1)

func record(id: int) -> Dictionary:
	return D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)

func book_name(id: int) -> String:
	return str(record(id).get("name",""))

## Bag cells (physical stacks) of `id`, as amounts.
func slots(id: int) -> Array:
	var out: Array=[]
	for uid: String in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and entry.get("name")==book_name(id):out.append(int(entry.get(STACK.QUANTITY,1)))
	return out

## Rows of the actual bag owner the original inventory window draws.
func bag_rows(id: int) -> int:
	var count: int=0
	for entry: Dictionary in w.hud.lineage_inventory_ui._inventory_entries():
		if str(entry.name)==book_name(id):count+=1
	return count

func admit_droppers(id: int) -> void:
	var count: int=0
	for row: Dictionary in SOURCE.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary=SOURCE.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty():continue
		D._current_source_document({"source_input_identity":SOURCE.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		count+=1
		if count>=12:break

## Floor drop rows of `id` from up to `limit` different original monsters.
func floor_entries(id: int, limit: int) -> Array:
	admit_droppers(id)
	var document: Dictionary=D.data()
	var item: Dictionary=record(id)
	var found: Array=[]
	if item.is_empty():return found
	item["source_m_item_id"]=id;item["bless_state"]="normal"
	for npc_key: Variant in document.get("drops",{}):
		for row: Variant in document.drops[npc_key]:
			if not row is Dictionary or int(row.get("ItemClassID",0))!=id or int(row.get("Bless",0))!=1 or int(row.get("RequiredQuestID",-1))!=0:continue
			var proof: Dictionary={"source_snapshot":"patch523","source_npc_id":int(npc_key),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[row.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			var candidate: Dictionary=item.duplicate(true);candidate["source_m_drop_proof"]=proof
			if ACQUIRE._proof_problem(candidate,proof,1).is_empty():found.append({"item_name":str(item.name),"quantity":1,"item_record":candidate,"source_m_drop_proof":proof})
			break
		if found.size()>=limit:break
	return found

## The real floor: spawn the drop, stand on it, tap it and 줍기.
func pick_up(entry: Dictionary) -> bool:
	for _attempt: int in range(3):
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

func grant(id: int, amount: int, fold: bool=true) -> bool:
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],ORIGIN)
	if not ck(staged.get("ok",false),"grant #%d: %s" % [id,str(staged.get("error",""))]):return false
	if not ck(w._save_game(true,staged.overrides)==OK,"grant #%d save" % id):return false
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
	if fold:w._refresh_inventory_hud(true)
	return true

func reload() -> void:
	w.item_instances={};w.inventory={}
	w._load_game(true)
	w._refresh_inventory_hud(true)

func _pack() -> void:
	ck(int(SOURCE.row("ItemClass",ERUPTION).get("IconID",0))==int(SOURCE.row("ItemClass",FIRE_BALL).get("IconID",-1)),"이럽션 and 파이어 볼 share the gold book icon")
	w.inventory={};w.item_instances={}
	ck(w._save_game(true)==OK,"clean bag save")
	# 1. Old save shape: one receipted stack per grant, saved unfolded.
	for _i: int in range(3):grant(BOOK,1,false)
	evidence["old_save_cells"]=slots(BOOK)
	ck(slots(BOOK).size()==3,"old save: one cell per grant (%s)" % str(slots(BOOK)))
	reload()
	ck(slots(BOOK)==[3] and bag_rows(BOOK)==1,"the old save folds into one cell on load (%s)" % str(slots(BOOK)))
	# 2. Floor pickups from two different monsters.
	var drops: Array=floor_entries(BOOK,2)
	if ck(drops.size()==2,"#%d drops from two original monsters" % BOOK):
		evidence["book_npcs"]=drops.map(func(e: Dictionary) -> int: return int(e.source_m_drop_proof.source_npc_id))
		for entry: Dictionary in drops:ck(await pick_up(entry),"floor pickup from monster %d" % int(entry.source_m_drop_proof.source_npc_id))
	ck(slots(BOOK)==[5],"floor pickups join the cell (%s)" % str(slots(BOOK)))
	# 3. The book's box, opened from the bag.
	if grant(BOOK_BOX,1):
		var box_name: String=book_name(BOOK_BOX)
		w.item_use_cooldowns={}
		w._on_inventory_item_activated(box_name)
		await frames(2)
		w._refresh_inventory_hud(true)
		ck(int(w.inventory.get(box_name,0))==0,"the box is opened")
	ck(slots(BOOK)==[6],"the box's book joins the cell (%s)" % str(slots(BOOK)))
	# 4. The shop/quest supplier grant and a recipe-output (catalog row) grant.
	grant(BOOK,1)
	var catalog: Dictionary=w._catalog_item_from_source_id(str(record(BOOK).get("sourceId","")))
	var crafted: Dictionary=STACK.stage_grant(catalog,1,w.item_instances,{"kind":"source523_compiled_craft","recipe_id":"test"})
	if ck(crafted.get("ok",false),"recipe-output grant staged"):
		var inventory: Dictionary=w.inventory.duplicate();inventory[book_name(BOOK)]=int(inventory.get(book_name(BOOK),0))+1
		ck(w._save_game(true,{"inventory":inventory,"item_instances":crafted.item_instances})==OK,"recipe-output grant save")
		w.inventory=inventory;w.item_instances=crafted.item_instances
		w._refresh_inventory_hud(true)
	evidence["book_cells"]=slots(BOOK)
	ck(slots(BOOK)==[8] and bag_rows(BOOK)==1,"floor, box, shop/quest and craft grants share one cell (%s)" % str(slots(BOOK)))
	# 5. Two different books with one icon stay two items.
	for id: int in [ERUPTION,ERUPTION,FIRE_BALL]:
		var entries: Array=floor_entries(id,1)
		if ck(not entries.is_empty(),"#%d drops" % id):ck(await pick_up(entries[0]),"floor pickup #%d" % id)
	w._refresh_inventory_hud(true)
	ck(slots(ERUPTION)==[2] and slots(FIRE_BALL)==[1],"이럽션 x2 one cell, 파이어 볼 its own cell (%s / %s)" % [str(slots(ERUPTION)),str(slots(FIRE_BALL))])
	ck(bag_rows(ERUPTION)==1 and bag_rows(FIRE_BALL)==1,"the bag draws one row per book")
	ck(w.patch523_owner_state_problem.is_empty(),"bag ownership validates")
	ck(w._save_game(true)==OK,"merged bag save")
	reload()
	ck(slots(BOOK)==[8] and slots(ERUPTION)==[2] and slots(FIRE_BALL)==[1],"cells survive a reload (%s %s %s)" % [str(slots(BOOK)),str(slots(ERUPTION)),str(slots(FIRE_BALL))])
	# 6. The slot readout.
	var bag: Object=w.hud.lineage_inventory_ui
	w._refresh_inventory_hud(true)
	w.hud.toggle_inventory() # the bag button
	await frames(4)
	var capacity: int=int(bag.call("_slot_capacity"))
	var shown: String=str(bag.capacity_label.text)
	evidence["capacity_text"]=shown
	ck(capacity==312,"bag capacity is the original MaxExtendableInventorySlotCount (%d)" % capacity)
	ck(shown.ends_with("/ %d" % capacity),"the readout shows it (%s)" % shown)
	ck(shown.ends_with("127 / 104")==false and capacity>=127,"a 127-cell bag is within the readout")
	var controller: Variant=w.hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and w.hud.original_inventory_is_open():
		var cells: int=w.hud.lineage_inventory_ui._inventory_entries().size()
		evidence["original_bag_open"]=true
		ck(shown.ends_with("%d / %d" % [cells,capacity]),"the original bag reads %d / %d (%s)" % [cells,capacity,shown])
		w.hud.toggle_inventory()
		await frames(2)
