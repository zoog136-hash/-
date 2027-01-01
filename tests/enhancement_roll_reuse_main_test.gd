extends SceneTree
## One enhancement roll reads the original rule of every bag item for the list
## and rolls on a copy of the bag. Rules and list texts of untouched items are
## kept and locked records are shared (world.gd _kept_enhancement_rule,
## _enhancement_shown): the list must equal one built from nothing, a refused
## save must put everything back, and no other item may get a new record.
## Pack-free: when a kept rule may be used, on actual Main with made-up rows.
## With --source523-pack: real rolls with original rings and scrolls.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const TRIM=preload("res://scripts/loot/save_provenance_trim.gd")
const RING: int=656
const SCROLL: int=226992
var checks: int=0
var failures: Array[String]=[]
var pack_ran: bool=false
var world: Node

## A quest owner of its own is asked about every name whose catalog record is
## looked up (World._find_catalog_item_record): it only notes the names.
class LookupNotes extends "res://scripts/quests/quest_auto_runner.gd":
	var asked: Array[String]=[]
	func held_record(name_value: String, instances: Dictionary) -> Dictionary:
		asked.append(name_value)
		return super.held_record(name_value,instances)

func _initialize() -> void:run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENHANCEMENT_ROLL_REUSE_FAIL ",label)
	return ok

func locked(value: Dictionary) -> Dictionary:
	TRIM.lock_records({"x":{"record":value}})
	return value

func keep(key: String, record: Dictionary, dated: Array=[]) -> void:
	world._enhancement_rules[key]=[record,{"success":70.0,"leaps":[{"gain":1}]},dated]

func reuse() -> void:
	var scroll: Dictionary={"name":"시험 주문서","source_bless_raw":1}
	var ring: Dictionary=locked({"name":"시험 반지","rows":[{"n":1}]})
	ck(world._kept_enhancement_rule("a",ring,scroll).is_empty(),"nothing is kept before the first answer")
	keep("a",ring)
	var answer: Dictionary=world._kept_enhancement_rule("a",ring,scroll)
	ck(answer.get("success")==70.0,"the same record and scroll reuse the rule")
	answer.success=1.0;answer.leaps[0].gain=9
	ck(world._kept_enhancement_rule("a",ring,scroll)=={"success":70.0,"leaps":[{"gain":1}]},"a caller's edit never reaches the kept rule")
	ck(not world._kept_enhancement_rule("a",ring.duplicate(true),scroll).is_empty(),"an equal record is the same item")
	ck(world._kept_enhancement_rule("a",{"name":"시험 반지","rows":[{"n":2}]},scroll).is_empty() and world._kept_enhancement_rule("b",ring,scroll).is_empty(),"another record or level is asked again")
	var past: Dictionary={"source_end_time_raw":1}
	ck(world._enhancement_dated(past) and not world._enhancement_dated(ring),"a use period is recognised")
	keep("p",ring,[past])
	ck(world._kept_enhancement_rule("p",ring,scroll).get("success",1.0)==0.0,"an ended use period refuses a kept rule")
	scroll.source_bless_raw=2
	ck(world._kept_enhancement_rule("a",ring,scroll).is_empty() and world._enhancement_rules.is_empty(),"a scroll edited in place drops every rule")
	for change: String in ["digest","archive"]:
		keep("a",ring)
		ck(not world._kept_enhancement_rule("a",ring,scroll).is_empty(),change+": kept before")
		if change=="digest":world._enhancement_rule_inputs[1]="other"
		else:world._enhancement_rule_inputs[2]=-1
		ck(world._kept_enhancement_rule("a",ring,scroll).is_empty(),change+": other rules drop it")

func rows(scroll: String) -> Array:
	return world._enhancement_candidates(world._scroll_kind(scroll),world._scroll_mode(scroll),scroll)

## The list reads the scroll once and no item's catalog record: every item holds
## its own.
func lookups(scroll: String) -> void:
	var owner: Variant=world.quest_auto
	var notes:=LookupNotes.new()
	var expected: String=var_to_str(rows(scroll))
	world.quest_auto=notes
	var listed: Array=rows(scroll)
	world.quest_auto=owner
	var of_scroll: int=notes.asked.count(scroll)
	ck(var_to_str(listed)==expected and listed.size()>=14,"the noted list is the same list")
	ck(of_scroll<listed.size(),"the scroll is looked up for the list, not for every item: %d of %d rows" % [of_scroll,listed.size()])
	ck(notes.asked.count(str(listed[0].name))==0,"an item with a record of its own is not looked up by its name: %d" % notes.asked.count(str(listed[0].name)))

## Items the scroll can never enhance are not asked again, and only those: an
## item whose level, blessing or record changed, another scroll and other rules
## are asked anew.
func refusals(scroll: String) -> void:
	var listed: Array=rows(scroll)
	var refused: Dictionary=world._enhancement_refused[2]
	ck(not refused.is_empty() and listed.all(func(row: Dictionary) -> bool:return not refused.has(row.instance_id)),"only refused items are remembered: %d" % refused.size())
	var ring: Dictionary=world.item_instances[listed[0].instance_id]
	# A listed ring noted as refused is left out while it is the same ring.
	for change: String in ["level","source_bless_code","blessed","record"]:
		refused[listed[0].instance_id]=[ring.record,world._enhancement_refusal_state(ring)]
		ck(rows(scroll).size()==listed.size()-1,change+": a remembered refusal is used")
		var had: bool=ring.has(change)
		var before: Variant=ring.get(change)
		if change=="record":ring[change]=(before as Dictionary).duplicate(true)
		else:ring[change]=3 if change=="level" else (0 if change=="source_bless_code" else not ring.get(change,false))
		# Listed, or refused by the rule for what it is now.
		var again: bool=rows(scroll).any(func(row: Dictionary) -> bool:return row.instance_id==listed[0].instance_id)
		# One blessing field alone is no state the game makes (a blessing sets them
		# all): the rule itself refuses such a ring, and says so for what it is now.
		var asked: Variant=refused.get(listed[0].instance_id)
		ck(again if change not in ["source_bless_code","blessed"] else again or asked is Array and asked[1]==world._enhancement_refusal_state(ring),change+": a changed item is asked again")
		var kept: String=var_to_str(rows(scroll))
		var memory: Array=world._enhancement_refused
		world._enhancement_refused=[[],null,{},{}]
		ck(kept==var_to_str(rows(scroll)),change+": the list with remembered refusals is the list without them")
		world._enhancement_refused=memory
		if had:ring[change]=before
		else:ring.erase(change)
		refused.erase(listed[0].instance_id)
	refused[listed[0].instance_id]=[ring.record,world._enhancement_refusal_state(ring)]
	world._enhancement_rule_inputs[2]=-1
	ck(var_to_str(rows(scroll))==var_to_str(listed),"other rules drop every refusal")
	refused=world._enhancement_refused[2]
	refused[listed[0].instance_id]=[ring.record,world._enhancement_refusal_state(ring)]
	world._enhancement_refused[0]=["source","normal","다른 주문서",false]
	ck(var_to_str(rows(scroll))==var_to_str(listed),"another scroll drops every refusal")

## The rows of the last list are used again for the items that did not change,
## and the list is the one made without them.
func kept_rows(scroll: String) -> void:
	var fresh: Callable=func() -> String:
		world.enhancement_rows_kept=false
		var made: String=var_to_str(rows(scroll))
		world.enhancement_rows_kept=true
		return made
	var listed: Array=rows(scroll)
	var bag: Dictionary=world.inventory.duplicate()
	var items: Dictionary=world.item_instances.duplicate()
	for uid: String in items:items[uid]=(items[uid] as Dictionary).duplicate()
	var next_id: int=world.next_item_instance_id
	var kept: Dictionary=world._enhancement_refused[3]
	ck(kept.size()>=14 and var_to_str(rows(scroll))==fresh.call(),"the rows are kept: %d of %d" % [kept.size(),listed.size()])
	var id: String=str(listed[0].instance_id)
	# A kept row is what the next list shows, so a mark put on it comes back.
	kept[id][2]["basis"]="kept"
	ck(rows(scroll)[0].basis=="kept","an unchanged item's row is used again")
	rows(scroll)[0]["stats_now"]["edited"]=1
	ck(not rows(scroll)[0].stats_now.has("edited"),"a caller's edit never reaches the kept row")
	var ring: Dictionary=world.item_instances[id]
	for change: String in ["level","source_bless_code","bless_state","blessed","record","name"]:
		rows(scroll)
		kept=world._enhancement_refused[3]
		if kept.has(id):kept[id][2]["basis"]="kept"
		var had: bool=ring.has(change)
		var before: Variant=ring.get(change)
		match change:
			"level":ring[change]=3
			"source_bless_code":ring[change]=2
			"bless_state":ring[change]="blessed"
			"blessed":ring[change]=not ring.get(change,false)
			"record":ring[change]=(before as Dictionary).duplicate(true)
			"name":
				ring[change]=str(before)+" 둘째"
				world.inventory[ring[change]]=1
				world.inventory[before]-=1
		var now: String=var_to_str(rows(scroll))
		ck(now==fresh.call() and not now.contains("\"kept\""),change+": a changed item gets a new row")
		if change=="name":
			world.inventory.erase(ring[change])
			world.inventory[before]+=1
		if had:ring[change]=before
		else:ring.erase(change)
		world._enhancement_refused=[[],null,{},{}]
	rows(scroll)
	var slot: String="ring1"
	var worn: Variant=world.equipped_items[slot]
	world.equipped_items[slot]={"name":ring.name,"instance_id":id}
	ck(rows(scroll).filter(func(row: Dictionary) -> bool:return row.instance_id==id)[0].equipped and var_to_str(rows(scroll))==fresh.call(),"a worn item says so")
	world.equipped_items[slot]=worn
	ck(not rows(scroll).filter(func(row: Dictionary) -> bool:return row.instance_id==id)[0].equipped,"and no longer when it is taken off")
	world._enhancement_refused[3][id][2]["basis"]="kept"
	world._enhancement_rule_inputs[2]=-1
	ck(not var_to_str(rows(scroll)).contains("\"kept\""),"other rules drop every row")
	world.inventory=bag
	world.item_instances=items
	world.next_item_instance_id=next_id

func state() -> Array:
	return [var_to_bytes(world.inventory),var_to_bytes(world.item_instances),var_to_bytes(world.equipped_items),world.gold,world.hp,world.mp,world.rng.state]

func rolls() -> void:
	world.gold=100000000
	if not ck(SUPPLY.commit(world,[{"item_class_id":RING,"amount":14,"bless_raw":1,"enchant":2},{"item_class_id":SCROLL,"amount":60,"bless_raw":1,"enchant":0}],{"kind":"qa_enhancement_reuse"}),"original rings and scrolls"):return
	var scroll: String=""
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		if int(proof.get("record",{}).get("source_item_class_id",0))==SCROLL:scroll=str(proof.record.name)
	ck(world._save_game(true)==OK,"the bag is saved and locked")
	var listed: Array=rows(scroll).filter(func(row: Dictionary) -> bool:return int(row.level)==2)
	if not ck(listed.size()==14,"the rings are listed (%d)" % listed.size()):return
	pack_ran=true
	lookups(scroll)
	refusals(scroll)
	kept_rows(scroll)
	world.enhancement_series_quiet=true
	# A refused save leaves everything as it was.
	for seed_value: int in range(1,5):
		world.rng.seed=seed_value
		var before: Array=state()
		world.equipment523.save_blocked=true
		world._attempt_enhancement(scroll,str(listed[0].target_id))
		world.equipment523.save_blocked=false
		ck(state()==before,"seed %d: a refused save restores items, scrolls, Adena and the roll" % seed_value)
	var seen: Dictionary={}
	for index: int in listed.size():
		var target: String=str(listed[index].target_id)
		var id: String=str(listed[index].instance_id)
		var records: Dictionary={}
		for uid: String in world.item_instances:records[uid]=world.item_instances[uid].record
		var others: Dictionary=world.item_instances.duplicate(true)
		world.rng.seed=1000+index
		var owned: int=int(world.inventory.get(scroll,0))
		world.enhancement_series_last={}
		world._attempt_enhancement(scroll,target)
		var last: Dictionary=world.enhancement_series_last
		seen[str(last.get("result",""))]=int(seen.get(str(last.get("result","")),0))+1
		ck(int(world.inventory.get(scroll,0))==owned-1,"roll %d spends one scroll" % index)
		ck(world.item_instances.has(id)==(last.get("result")!="destroy") and (last.get("result")!="success" or int(world.item_instances[id].level)==int(last.to)),"roll %d is on the item: %s" % [index,last])
		var kept_records: bool=true
		var same_entries: bool=true
		for uid: String in others:
			if uid==id or not world.item_instances.has(uid):continue
			if not others[uid].has(STACK.RECEIPT) and records[uid].is_read_only() and not is_same(records[uid],world.item_instances[uid].record):kept_records=false
			if str(others[uid].name)!=scroll and world.item_instances[uid]!=others[uid] and not others[uid].has(STACK.RECEIPT):same_entries=false
		ck(kept_records,"roll %d: no other item gets a new record" % index)
		ck(same_entries,"roll %d: no other item changes" % index)
		var warm: Array=rows(scroll)
		world._enhancement_rules.clear();world._enhancement_shown_rows.clear();world._enhancement_refused=[[],null,{},{}]
		ck(var_to_str(rows(scroll))==var_to_str(warm),"roll %d: the list equals one built from nothing" % index)
		rows(scroll)
	ck(seen.has("success") and seen.has("destroy"),"successes and losses are covered: "+str(seen))
	world.enhancement_series_quiet=false

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-1e9
	if ck(QA.enter_game(world),"actual Main started"):
		world.set_process(false)
		world.player.set_physics_process(false)
		for i: int in 4:await process_frame
		reuse()
		if PRESENCE.definitions():
			await QA.wait_for_aden_source(self,world)
			rolls()
	world.queue_free()
	await process_frame
	print("ENHANCEMENT_ROLL_REUSE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},pack_ran,"original enhancement rolls on actual Main")))
	quit(0 if failures.is_empty() else 1)
