extends SceneTree
## 다중 강화 rounds on actual Main with the original 523 pack
## (scripts/enhancement_series.gd round_once, World.enhancement_batch_*):
##  - one round rolls every picked item once and no more, is one save and one
##    HUD update, and the file on disk holds all of it;
##  - with the same random state its results, scrolls, Adena and next random
##    state are those of the single rolls made one after another;
##  - a refused save keeps bag, equipment, Adena, random state, records and the
##    file as they were, and the next round works again;
##  - the 안전 구간 is one round, and a token stack gives one unit to the goal;
##  - an item that failed or is gone is not rolled again, the rest go on.
const PRESENCE=preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const RING: int=656
const SCROLL: int=226992
const RINGS: int=35
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var scroll: String=""
var denied: int=0
var start: Dictionary={}
var ring_name: String=""

## A quest owner of its own is asked about every name whose catalog record is
## looked up (World._find_catalog_item_record): it only notes the names.
class LookupNotes extends "res://scripts/quests/quest_auto_runner.gd":
	var asked: Array[String]=[]
	func held_record(name_value: String, instances: Dictionary) -> Dictionary:
		asked.append(name_value)
		return super.held_record(name_value,instances)

func _initialize() -> void:run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENCHANT_ROUND_FAIL: ",label)
	return ok

func run() -> void:
	if PRESENCE.absent(self,"ENCHANT_MULTI_ROUND_RESULT","original rings and scrolls on actual Main"):return
	await exercise()
	print("ENCHANT_MULTI_ROUND_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func rings() -> Array:
	var ids: Array=[]
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==RING:ids.append(str(world.item_instances[uid].name)+"@@@"+uid)
	ids.sort()
	return ids

## What a roll may change; the live maps, not the file.
func ledger() -> Dictionary:
	var levels: Dictionary={}
	# A new stack (축복의 가루) has a random key of its own.
	for uid: String in world.item_instances:levels[uid if start.get("items",{}).has(uid) else "new "+str(world.item_instances[uid].name)]=int(world.item_instances[uid].get("level",0))
	return {"bag":world.inventory.duplicate(true),"levels":levels,"gold":world.gold,"rng":world.rng.state,"hp":world.hp,"mp":world.mp,"next":world.next_item_instance_id,
		"uses":world.consumable_service.export_state().duplicate(true),"fails":world.enhancement_failures,"events":world.unconfirmed523.state.get("event_counters",{}).duplicate(true)}

func deny(_path: String, _data: Dictionary) -> Error:
	denied+=1
	return ERR_CANT_CREATE

## The fixture's own live state, to roll the same rings twice.
func snapshot() -> Dictionary:
	return {"bag":world.inventory.duplicate(true),"items":world.item_instances.duplicate(true),"uses":world.consumable_service.export_state().duplicate(true),
		"content":world.unconfirmed523.state.duplicate(true),"gold":world.gold,"rng":world.rng.state,"hp":world.hp,"mp":world.mp,"next":world.next_item_instance_id,"fails":world.enhancement_failures}

func rewind(from: Dictionary) -> void:
	world.inventory=from.bag.duplicate(true)
	world.item_instances=from.items.duplicate(true)
	world.consumable_service.import_state(from.uses.duplicate(true))
	world.unconfirmed523.state=from.content.duplicate(true)
	world.gold=from.gold;world.rng.state=from.rng;world.hp=from.hp;world.mp=from.mp
	world.next_item_instance_id=from.next;world.enhancement_failures=from.fails
	world.mark_ownership_changed()
	world._invalidate_equipment_static()
	check(world._save_game_durable(true)==OK,"the fixture is saved again")

## [scrolls, Adena, ring levels, 축복의 가루] of a bag: the file's or the live one.
## The HUD update may fold the new powder into one stack after the save, so
## only its total is compared.
func holdings(bag: Dictionary, items: Dictionary, gold: int) -> Array:
	var levels: Dictionary={}
	for uid: String in start.items:
		if items.has(uid) and str(items[uid].get("name",""))==ring_name:levels[uid]=int(items[uid].get("level",0))
	var powder: int=0
	for name: String in bag:
		if name.contains("축복의 가루"):powder+=int(bag[name])
	return [int(bag.get(scroll,0)),gold,levels,powder]

func on_disk() -> Array:
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return holdings(data.inventory,data.item_instances,int(data.gold))

func live() -> Array:
	return holdings(world.inventory,world.item_instances,world.gold)

func exercise() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	if not check(QA.enter_game(world),"Main class selection"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.save_timer=-100000
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	world.gold=10000000
	if not check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":RINGS,"bless_raw":1,"enchant":2},{"item_class_id":SCROLL,"amount":500,"bless_raw":1,"enchant":0}],{"kind":"qa_multi_round"}),"35 original +2 rings and 500 scrolls"):return
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==SCROLL:scroll=str(world.item_instances[uid].name)
	check(world._save_game_durable(true)==OK,"fixture saved")
	var picks: Array=rings()
	if not check(picks.size()==RINGS,"35 rings"):return
	world.rng.seed=523
	start=snapshot()
	ring_name=picks[0].get_slice("@@@",0)
	world.deferred_save_enabled=true # as in the game: notes wait for a quiet moment
	# The single rolls, one after another, each with its own save.
	var started: int=Time.get_ticks_usec()
	world.enhancement_series_quiet=true
	var singles: Array=[]
	for raw: String in picks:
		world.enhancement_series_last={}
		world._attempt_enhancement(scroll,raw)
		singles.append(str(world.enhancement_series_last.get("result","")))
	world.enhancement_series_quiet=false
	evidence["single_rolls_ms"]=(Time.get_ticks_usec()-started)/1000
	world._finish_background_save(true)
	var want: Dictionary=ledger()
	check(not singles.has("") and singles.has("success") and singles.any(func(r: String) -> bool:return r!="success"),"every single roll was made, some failed: "+str(singles))
	# A refused save first: nothing of the round is kept.
	rewind(start)
	var before: Dictionary=ledger()
	var file: String=FileAccess.get_sha256(world.save_path())
	var logs: int=world.hud.log_history.size()
	world.equipment_collections.test_save_writer=deny
	var refused: RefCounted=world.enhancement_series_begin(scroll,picks,6)
	check(refused.round_once()==0 and denied==1 and refused.stop=="save" and refused.rolls==0 and refused.results.is_empty() and refused.steps.is_empty(),"a refused save: one attempt, nothing counts as rolled: "+str([denied,refused.stop,refused.rolls]))
	world.equipment_collections.test_save_writer=Callable()
	var kept: Dictionary=ledger()
	for key: String in before:check(kept[key]==before[key],"a refused save keeps "+key)
	check(FileAccess.get_sha256(world.save_path())==file and refused.round_once()==0,"the file is untouched and the series is over")
	check(world.hud.log_history.slice(logs).all(func(line: String) -> bool:return not line.contains("강화 성공") and not line.contains("소실")),"no result line for rolls that were not kept")
	refused.finish("",false)
	# The same rolls as one round.
	var publishes: int=hud_updates()
	var writes: int=world.equipment_collections.save_writes
	var series: RefCounted=world.enhancement_series_begin(scroll,picks,6)
	started=Time.get_ticks_usec()
	var owner: Variant=world.quest_auto
	var notes:=LookupNotes.new()
	world.quest_auto=notes
	var made: int=series.round_once()
	world.quest_auto=owner
	evidence["round_ms"]=(Time.get_ticks_usec()-started)/1000
	check(made==RINGS and series.steps.map(func(step: Dictionary) -> String:return str(step.result))==singles,"one round rolls the 35 rings once, with the single rolls' results")
	# Nothing changes between two rolls: the check of the whole round, the ready
	# check, its quote and the roll share one look at the scroll.
	check(notes.asked.count(scroll)<=RINGS*3+9,"the scroll is looked at once per roll (three name lookups): %d for %d rolls" % [notes.asked.count(scroll),RINGS])
	check(world._enhancement_batch.is_empty(),"nothing of the round is kept for later")
	check(world.equipment_collections.save_writes==writes+1,"one save (%d)" % (world.equipment_collections.save_writes-writes))
	check(hud_updates()==publishes+1,"one HUD update (%d)" % (hud_updates()-publishes))
	var full: int=world.hud_publish_counts.full
	var shown: String=JSON.stringify(world.hud.character_state,"",true,true)
	world._update_hud()
	check(full==world.hud_publish_counts.full-1 and shown==JSON.stringify(world.hud.character_state,"",true,true),"what that update shows is what a full publish shows")
	var got: Dictionary=ledger()
	for key: String in want:check(got[key]==want[key],"the round leaves the single rolls' "+key+("" if got[key]==want[key] else ": %s / %s" % [str(got[key]).left(200),str(want[key]).left(200)]))
	check(on_disk()==live(),"the whole round is on disk: "+str([on_disk(),live()]).left(600))
	check(singles.has("destroy") and on_disk()[3]>0,"with the 축복의 가루 of its lost rings: %d" % on_disk()[3])
	# The next round: only what is still in it.
	var left: int=singles.count("success")
	check(series.pending() and series.results.size()==RINGS-left,"failed and destroyed rings are done")
	check(series.round_once()==left,"the next round rolls the %d rings that rose" % left)
	while series.round_once()>0:pass
	var total: Dictionary=series.finish("",false)
	check(int(total.rolls)==series.steps.size() and int(world.inventory.get(scroll,0))==500-int(total.rolls),"one scroll per roll over all rounds: "+str([total.rolls,world.inventory.get(scroll,0)]))
	check(on_disk()==live(),"the last round is on disk")
	# Scrolls for a part of the round: the picked order gets them.
	rewind(start)
	world.gold=int(world.enhancement_series_quote(scroll,[picks[0]],3).cost)*3
	var poor: RefCounted=world.enhancement_series_begin(scroll,picks,4)
	check(poor.round_once()==3 and poor.stop=="adena" and world.gold==0 and poor.steps.map(func(step: Dictionary) -> String:return str(step.target))==picks.slice(0,3),"Adena for three: the first three picks are rolled and it says why it ended")
	check(on_disk()==live(),"a short round is saved as well")
	poor.finish("",false)
	# A round cut short by an error must not hold back later saves.
	check(world.enhancement_batch_begin() and world._save_game(true)==OK,"a running round holds saves back")
	await process_frame
	var cut: int=world.equipment_collections.save_writes
	world.gold+=1
	check(world._save_game_durable(true)==OK and world.equipment_collections.save_writes==cut+1,"a round left open in an earlier frame does not")
	safe_section()
	await tokens()
	world.queue_free()
	await process_frame

## The HUD is published once per round: in full, or, when no worn item was
## rolled, only what the bag shows (world.publish_bag_change_hud).
func hud_updates() -> int:
	return int(world.hud_publish_counts.full)+int(world.hud_publish_counts.bag_changes)

## 안전 구간 (2026-03-04 패치 노트): from +0 to the item's safe level in one
## go and one save, then +1 per round.
func safe_section() -> void:
	world.gold=100000000
	if not check(SUPPLY.commit(world,[{"item_class_id":2802,"amount":3,"bless_raw":1,"enchant":0},{"item_class_id":6411,"amount":100,"bless_raw":1,"enchant":0}],{"kind":"qa_enchant_round_safe"}),"three original gloves and scrolls"):return
	var gloves: Array=[]
	var armor: String=""
	for uid: String in world.item_instances:
		var id: int=int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))
		if id==2802:gloves.append(str(world.item_instances[uid].name)+"@@@"+uid)
		if id==6411:armor=str(world.item_instances[uid].name)
	gloves.sort()
	var rows: Array=world._enhancement_candidates(world._scroll_kind(armor),world._scroll_mode(armor),armor).filter(func(row: Dictionary) -> bool: return row.target_id in gloves)
	if not check(rows.size()==3 and int(rows[0].safe_level)>1,"the gloves have a 안전 구간: "+str(rows.map(func(row: Dictionary) -> int: return int(row.safe_level)))):return
	var safe: int=int(rows[0].safe_level)
	var writes: int=world.equipment_collections.save_writes
	var publishes: int=hud_updates()
	var series: RefCounted=world.enhancement_series_begin(armor,gloves,safe+1)
	# No ring is lost here, so nothing after the save folds stacks either.
	var journal: Dictionary=world.consumable_service.source_native_stack_uses
	check(series.next_is_safe() and series.round_once()==3*safe and gloves.all(func(raw: String) -> bool: return world._item_instance_level(raw.get_slice("@@@",1),"")==safe),"+0 to +%d at once" % safe)
	check(is_same(world.consumable_service.source_native_stack_uses,journal),"a roll writes its row and does not copy the use journal")
	check(world.equipment_collections.save_writes==writes+1 and hud_updates()==publishes+1,"one save and one HUD update for the 안전 구간")
	check(not series.next_is_safe() and series.next_level()==safe+1 and series.round_once()==3 and not series.pending(),"then one +1 round")
	series.finish("",false)

## A stack of enhancement tokens beside a glove: the unit the first roll splits
## off rises to the goal, the rest of the stack stays.
func tokens() -> void:
	if not check(SUPPLY.commit(world,[{"item_class_id":234774,"amount":3,"bless_raw":1,"enchant":0},{"item_class_id":2802,"amount":1,"bless_raw":1,"enchant":0},{"item_class_id":6411,"amount":9,"bless_raw":1,"enchant":0}],{"kind":"qa_enchant_round_token"}),"a token stack, a glove and scrolls"):return
	var token: String=""
	var glove: String=""
	var armor: String=""
	for uid: String in world.item_instances:
		var row: Dictionary=world.item_instances[uid]
		match int(row.get("record",{}).get("source_item_class_id",0)):
			234774:token=str(row.name)+"@@@"+uid
			2802:
				if int(row.get("level",0))==0:glove=str(row.name)+"@@@"+uid
			6411:armor=str(row.name)
	var uid: String=token.get_slice("@@@",1)
	var scrolls: int=int(world.inventory.get(armor,0))
	var series: RefCounted=world.enhancement_series_begin(armor,[token,glove],2)
	while series.round_once()>0:pass
	var ranked: Array=world.item_instances.keys().filter(func(id: String) -> bool: return int(world.item_instances[id].get(STACK.TOKEN_RANK,0))==2)
	check(series.results=={token:"goal",glove:"goal"} and series.rolls==4 and ranked.size()==1 and ranked[0]!=uid and int(world.inventory.get(armor,0))==scrolls-4,"one token and the glove reach +2 in four rolls: "+str([series.rolls,series.stop,series.results,ranked.size()]))
	check(int(STACK.proof(world,uid).get("remaining",0))==2 and not world.item_instances[uid].has(STACK.TOKEN_RANK),"the other two tokens stay as they were")
	series.finish("",false)
	world._load_game(true)
	check(ranked.all(func(id: String) -> bool: return int(world.item_instances.get(id,{}).get(STACK.TOKEN_RANK,0))==2) and int(world.inventory.get(armor,0))==scrolls-4,"and are the same after a reload")
	await process_frame
