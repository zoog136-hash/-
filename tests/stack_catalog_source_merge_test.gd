extends SceneTree
## 523.1260 "안겹쳐지는 아이템 여전히 존재": the same original stackable item
## from a definition grant (floor drop, box/quest reward, debug grant) and from
## a grant that stores the registered catalog row (crafting output, cash/box
## package, adopted plain balance) sat in separate bag slots: the catalog
## row's `desc` display copy was part of the stack identity. Actual Main with
## the installed 523 definitions: both kinds of grant fold into one slot of
## the real bag, and stay folded after save/reload.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const MERGE=preload("res://scripts/loot/native_stack_merge.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const ITEMS: Array[int]=[366,233,137] ## 가죽, 체력 회복제 (각인), 무기 마법 주문서
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok: failures.append(label); printerr("STACK_CATALOG_SOURCE_MERGE_FAIL ",label)
	return ok

func slots(w: Node, name_value: String) -> Array:
	var out: Array=[]
	for uid: String in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and entry.get("name")==name_value: out.append(int(entry.get(STACK.QUANTITY,1)))
	return out

func bag_rows(w: Node, name_value: String) -> int:
	var bag: Object=w.hud.lineage_inventory_ui
	var count: int=0
	for entry: Dictionary in bag._inventory_entries():
		if str(entry.name)==name_value: count+=1
	return count

func run() -> void:
	# Pure rule: a stored catalog description never splits two stacks.
	var left: Dictionary={"name":"x","level":0,"record":{"name":"x","source_item_class_id":1,"desc":"catalog copy"}}
	var right: Dictionary={"name":"x","level":0,"record":{"name":"x","source_item_class_id":1}}
	ck(MERGE.stack_identity(left)==MERGE.stack_identity(right),"catalog description is not stack identity")
	right.record["source_bless_raw"]=2
	ck(MERGE.stack_identity(left)!=MERGE.stack_identity(right),"other record state still separates stacks")
	# Phone 2026-12-08 (875 + 71, 3 + 3 in separate slots after #1311): the
	# planner keys a stack by the record the proof rebuilt from the current
	# definition, not by the stored copy, so stale/stamped stored fields
	# (shop stamp, image status, reward id) no longer split one ItemClass.
	var proven: Dictionary={"name":"x","source_item_class_id":1,"source_bless_raw":1}
	var stale: Dictionary={"name":"x","level":0,"record":{"name":"x","source_item_class_id":1,"source_bless_raw":1,"source523_shop_item_id":1,"source523_shop_use_origin":"shop","source_image_status":"old","source_reward_id":7}}
	var fresh: Dictionary={"name":"x","level":0,"record":proven.duplicate()}
	ck(MERGE.stack_identity(stale)!=MERGE.stack_identity(fresh),"fixture: the stored copies differ (the pre-fix split)")
	ck(MERGE.merge_identity(stale,{"record":proven})==MERGE.merge_identity(fresh,{"record":proven}),"stale stored record fields do not split one proven item")
	var other_bless: Dictionary=proven.duplicate();other_bless["source_bless_raw"]=2
	ck(MERGE.merge_identity(stale,{"record":proven})!=MERGE.merge_identity(fresh,{"record":other_bless}),"a different proven bless still separates")
	var ranked: Dictionary=fresh.duplicate(true);ranked["source_native_event_enhance_rank"]=3
	ck(MERGE.merge_identity(ranked,{"record":proven})!=MERGE.merge_identity(fresh,{"record":proven}),"entry-level state still separates")
	if not SOURCE.not_installed(): await runtime()
	print("STACK_CATALOG_SOURCE_MERGE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence,"original_checked":not SOURCE.not_installed()}, not SOURCE.not_installed(), "catalog/source stack merge on actual Main")))
	quit(0 if failures.is_empty() else 1)

func runtime() -> void:
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"): return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	w._clear_monsters(); w._clear_drops()
	w.inventory={}; w.item_instances={}
	ck(w._save_game(true)==OK,"clean bag save")
	for id: int in ITEMS:
		var record: Dictionary=D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)
		var catalog: Dictionary=w._catalog_item_from_source_id(str(record.get("sourceId","")))
		if not ck(not record.is_empty() and not catalog.is_empty(),"definition and catalog rows #%d" % id): continue
		var name_value: String=str(record.name)
		# 1. Definition grant (drop/box/quest/debug path).
		var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		if not ck(staged.get("ok",false),"definition grant #%d %s" % [id,str(staged.get("error",""))]): continue
		ck(w._save_game(true,staged.overrides)==OK,"definition grant save #%d" % id)
		w.inventory=staged.overrides.inventory; w.item_instances=staged.overrides.item_instances
		w._refresh_inventory_hud(true)
		# 2. Catalog-row grant (craft output / package path).
		var crafted: Dictionary=STACK.stage_grant(catalog,3,w.item_instances,{"kind":"source523_compiled_craft","recipe_id":"test"})
		if not ck(crafted.get("ok",false),"catalog-row grant #%d" % id): continue
		var inventory: Dictionary=w.inventory.duplicate(); inventory[name_value]=int(inventory.get(name_value,0))+3
		ck(w._save_game(true,{"inventory":inventory,"item_instances":crafted.item_instances})==OK,"catalog-row grant save #%d" % id)
		w.inventory=inventory; w.item_instances=crafted.item_instances
		w._refresh_inventory_hud(true)
		# 3. A plain name-keyed balance adopted through the real owner.
		w.inventory[name_value]=int(w.inventory[name_value])+4
		var adopted: Dictionary=STACK.adopt_plain_balance(w,name_value,catalog)
		ck(adopted.get("ok",false),"plain balance adopted #%d" % id)
		w._refresh_inventory_hud(true)
		# 4. An older stack whose stored record carries fields today's grants
		# do not (shop stamp, image status): the phone's 875 + 71 split.
		var stamped: Dictionary=w.item_instances.duplicate(true)
		var stamped_staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		if ck(stamped_staged.get("ok",false),"stale-record grant #%d" % id):
			stamped=stamped_staged.overrides.item_instances.duplicate(true)
			for uid: String in stamped:
				if stamped[uid] is Dictionary and stamped[uid].get("name")==name_value and not w.item_instances.has(uid):
					var stale_record: Dictionary=(stamped[uid].record as Dictionary).duplicate(true)
					stale_record["source523_shop_item_id"]=id;stale_record["source523_shop_use_origin"]="stale fixture";stale_record["source_image_status"]="stale fixture"
					stamped[uid]["record"]=stale_record
			ck(w._save_game(true,{"inventory":stamped_staged.overrides.inventory,"item_instances":stamped})==OK,"stale-record save #%d" % id)
			w.inventory=stamped_staged.overrides.inventory; w.item_instances=stamped
			w._refresh_inventory_hud(true)
		evidence[str(id)]=slots(w,name_value)
		ck(slots(w,name_value)==[10],"#%d: drop/box, craft, adopted and stale-record stacks share one slot %s" % [id,str(slots(w,name_value))])
		ck(bag_rows(w,name_value)==1,"#%d: the actual bag shows one row (%d)" % [id,bag_rows(w,name_value)])
	ck(w.patch523_owner_state_problem.is_empty(),"bag ownership still validates")
	ck(w._save_game(true)==OK,"merged bag save")
	w.item_instances={}; w.inventory={}
	w._load_game(true)
	for id: int in ITEMS:
		var name_value: String=str(D.variant_item(D.definition_id(str(id)).get("native_record",{}),1).get("name",""))
		ck(slots(w,name_value)==[10],"#%d stays one slot after reload %s" % [id,str(slots(w,name_value))])
	w.queue_free()
	await process_frame
