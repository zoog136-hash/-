extends SceneTree
## A device with no matching prepared index builds it after Loading in small
## slices (runtime_index_repair.gd) and later sessions read it from the bake:
## - whole-market and named searches return exactly the rows the uncached
##   path returned (same order, prices, counts), and skill card lookups
##   (skill key, book, learning levels) are unchanged;
## - no slice runs far past its budget; the bake is the one
##   load_prepared_index() reads (same name, key and format).
## Needs the original definitions (--source523-pack=<pack> or
## TWILIGHT_PATCH523_CONTENT); without them only the driver rules run.
const QA=preload("res://tests/qa_class_selection.gd")
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
const REPAIR=preload("res://scripts/boot/runtime_index_repair.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures.append(label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var idle=REPAIR.new()
	idle.tick(null,1.0)
	check(not idle.done(),"no world: nothing runs and nothing is marked done")
	if not SOURCE.not_installed(): await actual()
	print("RUNTIME_INDEX_REPAIR_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func cards_of(world: Node) -> Array:
	var ids: Array=[]
	for row: Dictionary in SOURCE.related("BuffCard","BuffCardDeckID",world.skill_cards523.DECK): ids.append(int(row.get("ID",0)))
	ids.sort()
	return ids

func skill_rows(world: Node, ids: Array) -> Array:
	var rows: Array=[]
	for id: int in ids: rows.append([id,world.skill_cards523.skill_key(id),world.skill_cards523._book_item_for(id),world.skill_cards523.may_learn_at(id,1,90)])
	return rows

func actual() -> void:
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	# Test-only: a living player, so the world keeps ticking.
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	var overlay: Variant=world.death_recovery.get("death_overlay")
	if overlay is Node and is_instance_valid(overlay):(overlay as Node).queue_free()
	world.field_population.set_process(false)
	world._clear_monsters()
	# Start from the state of a device whose prepared indexes did not match.
	world.static_index_repair=REPAIR.new()
	MARKET._index_generation=-1
	MARKET._index={}
	world.skill_cards523._index_generation=-1
	check(not MARKET.index_ready() and not world.skill_cards523.index_ready(),"both indexes start unbuilt")
	var market=load("res://scripts/exchange/trade523_market.gd").new()
	check(market.configure(world).get("ok",false),"the live market configures")
	var queries: Array=[[0,""],[0,"주문서"],[0,"물약"]]
	var before: Array=[]
	var at: int=Time.get_ticks_usec()
	for query: Array in queries: before.append(market.search(int(query[0]),str(query[1])))
	evidence["uncached_search_ms"]=(Time.get_ticks_usec()-at)/1000.0
	var ids: Array=cards_of(world)
	var skill_before: Array=skill_rows(world,ids)
	var frames: int=0
	var worst: int=0
	while not world.static_index_repair.done() and frames<20000:
		# Test-only: nothing on the field ends the run (a death stops the world tick).
		world.hp=maxi(int(world.hp),999999)
		if world.death_recovery.blocked():world.death_recovery.state=world.death_recovery.fresh()
		var started: int=Time.get_ticks_usec()
		await process_frame
		worst=maxi(worst,Time.get_ticks_usec()-started)
		frames+=1
	evidence["repair"]=world.static_index_repair.stats.duplicate(true)
	evidence["frames"]=frames
	check(world.static_index_repair.done() and MARKET.index_ready() and world.skill_cards523.index_ready(),"the device builds both indexes after Loading: "+str(world.static_index_repair.stats))
	for name: String in ["market","skill_cards"]:
		var row: Dictionary=world.static_index_repair.stats.get(name,{})
		# A step checks the budget between entries; only an entry read for the
		# first time this session (as an uncached search would at its tap)
		# can run past it, so at most 1 % of the slices exceed a 60 fps frame.
		check(int(row.get("over_16ms",0))*100<=maxi(1,int(row.get("frames",0))),"%s slices keep the frame budget (%d of %d over 16 ms, max %d us)" % [name,int(row.get("over_16ms",0)),int(row.get("frames",0)),int(row.get("max_usec",0))])
	var after: Array=[]
	at=Time.get_ticks_usec()
	for query: Array in queries: after.append(market.search(int(query[0]),str(query[1])))
	evidence["indexed_search_ms"]=(Time.get_ticks_usec()-at)/1000.0
	for index: int in queries.size():
		check(after[index]==before[index],"indexed search %s returns exactly the uncached rows (%d)" % [str(queries[index]),before[index].size()])
	check(skill_rows(world,ids)==skill_before,"skill card lookups are unchanged (%d cards)" % ids.size())
	# An index entry must match the live record in every field, even if a
	# search currently hides its price or its deadline has passed.
	var mismatched: int=0
	var template_rows: int=0
	for id: int in MARKET._index:
		var info: Dictionary=market.item(id)
		if info.is_empty() or MARKET._index[id]!=[info.name,int(info.grade),int(info.max_stack),MARKET.has_deadline(info.record),MARKET._grant_identity(info.record)]:
			mismatched+=1
		var local: Dictionary=market._local_record(id)
		var original: Dictionary=SOURCE.row("ItemClass",id)
		if MARKET._index_record(id,local,original).is_empty():continue
		template_rows+=1
		if template_rows==1:
			var changed: Dictionary=local.duplicate()
			changed.sourceId="foreign"
			check(MARKET._index_record(id,changed,original).is_empty(),"changed catalog cannot use template")
			check(MARKET._index_record(id,local,{}).is_empty(),"missing original cannot use template")
	evidence["template_rows"]=template_rows
	check(mismatched==0,"all prepared entries agree with live item()")
	# A later session: the same bake through the ordinary reader.
	MARKET._index_generation=-1
	MARKET._index={}
	world.skill_cards523._index_generation=-1
	check(MARKET.load_prepared_index() and world.skill_cards523.load_prepared_index(),"the next session reads both bakes with load_prepared_index()")
	var reloaded: Array=[]
	for query: Array in queries: reloaded.append(market.search(int(query[0]),str(query[1])))
	check(reloaded==before,"searches from the reloaded bake match")
	world.queue_free()
	await process_frame
