extends "res://tests/patch523_enhancement_main_test.gd"
const ROSTER=preload("res://scripts/monsters/base508_source_roster.gd")
const COMBAT=preload("res://scripts/crafting/patch523_equipment_combat.gd")
const EQUIP_LIMIT=preload("res://scripts/loot/current523_equip_group_limit.gd")
const SOURCE523=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
var ui_only: bool=false

## Fail-fast harness shared by this test and every test extending it. A
## SCRIPT ERROR aborts run() without reaching its result/quit (2026-12-10:
## the pack run then hung until the 2400 s timeout); _guarded_run() records
## that as a failure and quits, and _process() enforces a wall-clock deadline
## (TWILIGHT_TEST_DEADLINE_SEC or -- --deadline-sec=N, default 2100 s).
## Tests put their counts in result_counts as they go, so an aborted run still
## prints them on its result line.
var result_counts: Dictionary={}
var _deadline_msec: int=0
var _aborted: bool=false

## The result line tag of this test (each extending test overrides it).
func result_tag() -> String:
	return "PATCH523_EQUIPMENT_INVOKE_MAIN_RESULT"

func _initialize() -> void:
	var deadline: int=int(OS.get_environment("TWILIGHT_TEST_DEADLINE_SEC")) if OS.get_environment("TWILIGHT_TEST_DEADLINE_SEC").is_valid_int() else 2100
	for argument: String in OS.get_cmdline_user_args():
		if argument=="--ui-only":ui_only=true
		if argument.begins_with("--capture-dir="):captures=argument.trim_prefix("--capture-dir=")
		if argument.begins_with("--deadline-sec=") and argument.trim_prefix("--deadline-sec=").is_valid_int():deadline=int(argument.trim_prefix("--deadline-sec="))
	_deadline_msec=Time.get_ticks_msec()+maxi(1,deadline)*1000
	call_deferred("_guarded_run")

func _guarded_run() -> void:
	if SOURCE523.not_installed():
		# Pack-only: nothing meaningful runs without the original 523 pack.
		print(result_tag()," ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},false,"actual Main with the original-compiled equipment rules")))
		quit(0 if failures.is_empty() else 1)
		return
	await run()
	# A finished run() has called quit(), so no further frame arrives here.
	await process_frame;await process_frame
	abort("run() ended before its result line (SCRIPT ERROR above)")

func _process(_delta: float) -> bool:
	if not _aborted and _deadline_msec>0 and Time.get_ticks_msec()>_deadline_msec:abort("deadline exceeded")
	return false

func abort(reason: String) -> void:
	if _aborted:return
	_aborted=true
	failures.append("aborted: "+reason)
	printerr("PATCH523_ENHANCE_FAIL: aborted: ",reason)
	var line: Dictionary={"checks":checks,"failures":failures,"aborted":reason}
	line.merge(result_counts)
	print(result_tag()," ",JSON.stringify(line))
	quit(1)

## Source ids with a compiled equipment runtime, resident or offloaded to the
## bake record file (data.equipment_runtime is then only the RUNTIME_MARK).
func runtime_ids(book: Object) -> Array:
	var runtime: Dictionary=book.data.get("equipment_runtime",{})
	return book._runtime_ids.keys() if runtime.get(book.RUNTIME_MARK)==true else runtime.keys()

## The original enchant effect rows of one item: the rules model keeps them
## on the shared original reader (twilight_source_lazy), read back through
## item_entry() exactly as the runtime (effect_evidence, FINAL.base) does.
func enchant_effects(book: Object,id: String) -> Array:
	var rows: Variant=book.item_entry(id).get("enchant_effects",[])
	return rows if rows is Array else []

## monster_db is empty since 2026-11-10 (NPCs come from the 523 pack): the
## controlled actor then gets a plain fixture record with the same combat
## inputs, as patch523_local_status_main_test.
func setup_fixture_actor(world: TwilightWorld,actor: TwilightMonster,label: String) -> bool:
	if not world.monster_db.is_empty():return actor.setup(world.monster_db[0].duplicate(true),world.player,world,world._monster_texture(world.monster_db[0]))
	return actor.setup({"name":label,"hp":1000000,"lv":1,"ac":0,"mr":0},world.player,world,null)

func equip_source(world: TwilightWorld,id: String,rank: int,bless: int) -> Dictionary:
	var source: Dictionary=world.patch523_equipment.record(id)
	var job: String=world.job_class
	if not world.PATCH523_ITEM_USE.reason(source,100,world.BASE508.source_class_id(job)).is_empty() or (source.get("slot")=="weapon" and not world._weapon_allowed_for_job(source,job)):
		for candidate: String in world.JOB_ALLOWED_WEAPONS:
			if not world.PATCH523_ITEM_USE.reason(source,100,world.BASE508.source_class_id(candidate)).is_empty():continue
			if source.get("slot")=="weapon" and not world._weapon_allowed_for_job(source,candidate):continue
			job=candidate;break
	check(QA.enter_game(world,job),"real class UI for source invoke equipment "+id)
	world.level=100
	var record: Dictionary=own(world,id,rank,bless)
	var slot: String=world._equipment_slot_base(record)
	if slot in ["earring","ring","seal"]:slot+="1"
	world._equip_reference_in_slot(str(record.name)+"@@@90001",slot)
	check(world.equipped_items.get(slot,{}).get("instance_id")=="90001","actual source physical item equips "+id)
	return record

var _wearable: Dictionary={}
func wearable(world: TwilightWorld,id: String) -> bool:
	if _wearable.has(id):return _wearable[id]
	var source: Dictionary=world.patch523_equipment.record(id)
	var ok: bool=false
	for job: String in world.JOB_ALLOWED_WEAPONS:
		if world.PATCH523_ITEM_USE.reason(source,100,world.BASE508.source_class_id(job)).is_empty() and (source.get("slot")!="weapon" or world._weapon_allowed_for_job(source,job)):ok=true;break
	_wearable[id]=ok
	return ok

func seed_integer(world: TwilightWorld,weight: int,success: bool) -> void:
	var probe:=RandomNumberGenerator.new()
	for seed: int in range(100000):
		probe.seed=seed
		var value: int=probe.randi_range(0,999999)
		if (value<weight)==success:world.rng.seed=seed;return
	check(false,"source invoke integer interval reachable")

func run() -> void:
	var managed_install: bool=true # rules are compiled from the original pack (private rules file retired)
	var world: TwilightWorld=(load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world);world.set_process(false);world.save_timer=-100000
	check(QA.enter_game(world),"actual Main/class confirmation")
	world.player.set_physics_process(false);world.field_population.set_process(false)
	var book: Object=world.patch523_equipment
	var initial_digest: String=book.digest
	# The accepted model keeps "source_files" empty on purpose since #1230
	# (patch523_rules_projection.gd: the compiler always cleared it before
	# serializing; the pinned source archive SHA identifies the tables). The
	# cold tables are read back through materialized_data() (verification
	# reader) because the bounded model keeps them on storage.
	var whole: Dictionary=book.materialized_data()
	check(book.problem.is_empty() and str(whole.get("source_archive_sha256",""))==SOURCE523.SOURCE_SHA and whole.source_files.is_empty(),"pinned source archive loaded (source_files kept empty by the accepted model)")
	check(whole.enchantment.InvokeOption.size()==2216 and whole.enchantment.InvokeOptionType.size()==71,"whole source invoke and type tables retained")
	var target: TwilightMonster=world.MONSTER_SCENE.instantiate()
	# A harness-owned actor uses the production NPC scene while remaining out
	# of the field population pool, which legitimately recycles unregistered mobs.
	world.add_child(target);target.global_position=world.player.global_position+Vector2(32,0)
	# monster_db is the pre-November NPC list; with the 523 pack it is empty and
	# NPCs come from the source roster, the field population's own path
	# (base508_source_roster.for_spawn, as patch523_auto_target_main_test).
	var native_npc: bool=world.monster_db.is_empty()
	# The spawn host is the map the actor is admitted on (the current523
	# field's own map, not active_map_id "aden_world").
	var npc_record: Dictionary=ROSTER.for_spawn("lineagem_base508:npc:257:spawn:803:territory:563",TwilightMonster.spawn_host_map_id(world)) if native_npc else world.monster_db[0].duplicate(true)
	check(not npc_record.is_empty(),"existing game NPC definition exists")
	# A phone's cooked pack reads the first picture of a body in the background and
	# refuses it until then; the field asks again, and so does this. Nothing else
	# that refuses it is asked twice.
	var ready: bool=target.setup(npc_record,world.player,world,null if native_npc else world._monster_texture(npc_record))
	for again: int in 600:
		if ready or str(target.get_meta("patch523_spawn_hold",""))!="current523_view_deferred":break
		await process_frame
		target=world.MONSTER_SCENE.instantiate()
		world.add_child(target);target.global_position=world.player.global_position+Vector2(32,0)
		ready=target.setup(npc_record,world.player,world,null if native_npc else world._monster_texture(npc_record))
	check(ready,"actual Monster setup")
	if not ready:
		print(result_tag()," ",JSON.stringify({"checks":checks,"failures":failures}))
		quit(1)
		return
	target.set_physics_process(false);target.set_process(false);target.social_alert_cooldown=1000000
	# Only this test target's HP is enlarged to observe all source hits without
	# killing it or generating loot. This is not an original-NPC-stat claim.
	target.max_hp=1000000;target.hp=target.max_hp;target.hp_bar.max_value=target.max_hp
	var cases: Dictionary={}
	# The bounded rules model offloads the per-item runtime to its record file
	# (data.equipment_runtime is then only the RUNTIME_MARK); read every item
	# through the public accessor, as the game does.
	for id: String in runtime_ids(book):
		var runtime: Dictionary=book.equipment_runtime_of(id)
		if runtime.is_empty():continue
		for bless: String in runtime.invokes:
			for rank: String in runtime.invokes[bless]:
				for row: Dictionary in runtime.invokes[bless][rank]:
					# A row can be carried by several items; drive it through one a
					# playable class can wear (e.g. 247388 is 나이트템플러-only).
					if not cases.has(int(row.row_id)) or (not cases[int(row.row_id)].wearable and wearable(world,id)):
						cases[int(row.row_id)]={"id":id,"bless":int(bless),"rank":int(rank),"row":row,"wearable":wearable(world,id)}
	# Measured 2026-12-09 on main after #1473 (live InvokeOptions projected
	# from float definition rows), identical with and without the original
	# 523 pack: 1733 distinct InvokeOption rows are connected to native
	# equipment. This matrix drives the two numeric kinds whose whole effect
	# is the hit/defence amount (attack_fixed_damage through on_hit,
	# defence_flat_reduction through incoming): 33 + 98 = 131 rows, every one
	# of them. The spell, counter and weapon-scale kinds are driven by
	# items523_equipment_enchant_spell_test, patch523_native_equipment_spell_main_test
	# (the weapon-scale pack test was retired with the drop-ZIP store, 2026-12-10).
	var by_kind: Dictionary={}
	for row_id: int in cases:by_kind[cases[row_id].row.kind]=int(by_kind.get(cases[row_id].row.kind,0))+1
	check(cases.size()==1733 and by_kind=={"attack_fixed_damage":33,"attack_source_spell":1555,"attack_weapon_scale":15,"defence_fixed_counter":32,"defence_flat_reduction":98},"all connected source invoke rows by kind "+JSON.stringify(by_kind))
	for row_id: int in cases.keys():
		if not cases[row_id].row.kind in ["attack_fixed_damage","defence_flat_reduction"]:cases.erase(row_id)
	check(cases.size()==131,"all131 connected numeric hit/defence invoke rows, not a few samples ("+str(cases.size())+")")
	var unwearable: Array=[]
	for row_id: int in cases:
		if not cases[row_id].wearable:unwearable.append(row_id)
	check(unwearable.is_empty(),"every numeric invoke row has a carrier a playable class can wear "+str(unwearable))
	var seen: int=0
	for case: Dictionary in ([] if ui_only else cases.values()):
		var record: Dictionary=equip_source(world,case.id,case.rank,case.bless)
		var row: Dictionary=case.row
		check(COMBAT.valid(row),"source numeric invoke remains typed "+str(row.row_id))
		var kind: String="ranged" if int(row.option.AttackTypeID)==2 else "melee"
		var before_rng: int=world.rng.state
		var active: Array=COMBAT.active(world,row.kind)
		check(active.size()==1 and int(active[0].row_id)==int(row.row_id),"actual worn source row selected "+str(row.row_id))
		check(world.rng.state==before_rng,"source preview never rolls "+str(row.row_id))
		var probability: int=int(row.probability)
		if probability>0:seed_integer(world,probability,true)
		target.hp=target.max_hp
		var result: int=777
		if row.kind=="attack_fixed_damage":COMBAT.on_hit(world,target,kind,true,false)
		else:result=COMBAT.incoming(world,target,kind,777)
		check(COMBAT.fired.size()==(1 if probability>0 else 0),"actual source proc/zero branch "+str(row.row_id))
		var amount: int=int(row.option.Param1) if probability>0 else 0
		check(target.hp==target.max_hp-amount if row.kind=="attack_fixed_damage" else result==777-amount,"actual fixed source amount "+str(row.row_id))
		if probability<1000000 and probability>0:
			seed_integer(world,probability,false);target.hp=target.max_hp
			if row.kind=="attack_fixed_damage":COMBAT.on_hit(world,target,kind,true,false)
			else:result=COMBAT.incoming(world,target,kind,777)
			check(COMBAT.fired.is_empty() and (target.hp==target.max_hp if row.kind=="attack_fixed_damage" else result==777),"actual original failure interval "+str(row.row_id))
		check(world._save_game(true)==OK,"every connected source row saves through actual Main "+str(row.row_id))
		world._load_game(true)
		var restored: Array=COMBAT.active(world,row.kind)
		check(restored.size()==1 and int(restored[0].row_id)==int(row.row_id) and int(restored[0].probability)==probability and int(restored[0].option.Param1)==int(row.option.Param1),"every connected source row restores original chance/amount/identity "+str(row.row_id))
		check(world.patch523_equipment.bless_code(world.item_instances["90001"])==int(case.bless) and int(world.item_instances["90001"].level)==int(case.rank),"every source physical blessing/level survives "+str(row.row_id))
		check(book._state_matches(world.item_instances["90001"],{"source_id":str(case.id),"level":int(case.rank),"bless_code":int(case.bless)},false),"derived source invokes remain exact valid crafting material state "+str(row.row_id))
		seen+=1
	print("PATCH523_EQUIPMENT_INVOKE_ALL_ROWS ",JSON.stringify({"source_rows":cases.size(),"actual_rows_executed":seen,"matrix_skipped":ui_only}))
	# Real weapon/passive event dispatch, then exact non-spell qualification.
	var record: Dictionary=equip_source(world,"632",5,1)
	seed_integer(world,20000,true);target.hp=target.max_hp
	world._try_trigger_passives("on_hit",target,"melee",true,false)
	check(not COMBAT.fired.is_empty() and target.hp<=target.max_hp-20,"actual successful-hit world event fires source equipment effect")
	var snapshot: int=world.rng.state;target.hp=target.max_hp
	COMBAT.on_hit(world,target,"magic",true,true)
	check(COMBAT.fired.is_empty() and target.hp==target.max_hp and world.rng.state==snapshot,"normal-hit source invoke never leaks to spells")
	# 632 is an Ear item of EquipGroup 78. The original EquipSlotConfig allows
	# one Ear item per group (current523_equip_group_limit.gd, user decision
	# 2026-11-13), so its second copy is refused in the real second slot.
	world.inventory[str(record.name)]=2;world._sync_item_instances()
	var second_ear: String=""
	for id: String in world.item_instances:
		if id!="90001" and world.item_instances[id].name==record.name:second_ear=id;break
	check(not second_ear.is_empty(),"second physical source earring exists")
	if not second_ear.is_empty():
		world._equip_reference_in_slot(str(record.name)+"@@@"+second_ear,"earring2")
		var ear_limit: String=EQUIP_LIMIT.reason(world.item_instances[second_ear].record,"earring2",{"earring1":world.item_instances["90001"].record})
		check(world.equipped_items.get("earring2",{}).get("instance_id")!=second_ear and not ear_limit.is_empty(),"original Ear group limit refuses a second copy of the same group "+ear_limit)
	# Two real copies of a Finger item (MaxDuplicationPerItemClassID 2: ring
	# 2401, defence_flat_reduction) equip through the existing UI/API. Each
	# worn copy rolls its own InvokeOption (duplicate_invoke_policy
	# independent_physical_items: no original rule, user decision 2026-12-09).
	var ring_ranks: Array=[]
	var ring_bless: int=1
	for case: Dictionary in cases.values():
		if case.id=="2401":ring_ranks.append(int(case.rank));ring_bless=int(case.bless)
	ring_ranks.sort()
	check(ring_ranks.size()>=2,"ring 2401 carries flat reduction rows at several levels "+str(ring_ranks))
	var second: String=""
	var high: int=int(ring_ranks.back()) if not ring_ranks.is_empty() else 8
	if ring_ranks.size()>=2:
		var ring: Dictionary=equip_source(world,"2401",int(ring_ranks.front()),ring_bless)
		world.inventory[str(ring.name)]=2;world._sync_item_instances()
		for id: String in world.item_instances:
			if id!="90001" and world.item_instances[id].name==ring.name:second=id;break
	check(not second.is_empty(),"second physical source ring exists")
	if not second.is_empty():
		world.item_instances[second].level=high
		var ring_slot: String="ring2" if world.equipped_items.get("ring1",{}).get("instance_id")=="90001" else "ring1"
		world._equip_reference_in_slot(str(world.item_instances[second].name)+"@@@"+second,ring_slot)
		check(world.equipped_items.get(ring_slot,{}).get("instance_id")==second,"second source copy equips in real second slot")
		check(COMBAT.ENHANCE.policy().get("duplicate_invoke_policy")=="independent_physical_items","user decision 2026-12-09: worn copies invoke independently")
		var active: Array=COMBAT.active(world,"defence_flat_reduction")
		var copies: Array=[]
		for effect: Dictionary in active:copies.append(str(effect.instance_id))
		copies.sort()
		var expected_copies: Array=["90001",second]
		expected_copies.sort()
		check(active.size()==2 and copies==expected_copies,"each worn copy of the same ring invokes on its own "+str(copies))
		var by_copy: Dictionary={}
		for effect: Dictionary in active:by_copy[str(effect.instance_id)]=int(effect.probability)
		check(by_copy.size()==2 and by_copy.get(second,0)>=by_copy.get("90001",0),"each copy keeps its own level's source chance "+JSON.stringify(by_copy))
		check(world._save_game(true)==OK,"source invoke physical records save durably")
		world._load_game(true)
		check(COMBAT.active(world,"defence_flat_reduction").size()==2,"independent copies survive actual reload")
		var candidates: Array=world._enhancement_candidates("accessory","normal","장신구 마법 주문서 (각인)")
		# Roomtis uses its own original scroll group, so its existing numeric
		# effect information is also available in the original equipment view.
		check(COMBAT.summary(world.item_instances[second].record,high).contains("발동"),"source invoke UI description is connected to actual saved record")
		# The information checks below are about earring 632 (+5, its fixed
		# hit-damage row): wear it again as the inspected physical item.
		equip_source(world,"632",5,1)
		world.hud.open_patch523_equipment_info();await process_frame
		var information: Control=world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
		check(information!=null,"actual source equipment information UI opens")
		if information!=null:
			var matching_scroll: bool=false
			for index: int in range(information.scroll_ids.size()):
				var evidence: Dictionary=book.enhancement_evidence(632,int(information.scroll_ids[index]),5,1,1)
				if not evidence.groups.is_empty() and not evidence.probabilities.is_empty():
					information.scroll.select(index);information.scroll.item_selected.emit(index);matching_scroll=true;break
			check(matching_scroll,"actual original compatible scroll is selectable in source information")
			check(information.detail.text.contains("적중 추가 피해"),"source invoke amount/chance appears in actual detail")
			check(information.detail.text.contains("발동 확률 +2.00% · 적용 연결"),"raw source evidence correctly identifies the active invoke row")
			var scroll: ScrollContainer=information.find_child("Patch523EquipmentScroll",true,false)
			scroll.scroll_vertical=100000
			await capture("source-equipment-invoke-information")
	# Real NPC player_hit signal reaches the defensive hook. Use a traversable
	# non-safe point; ordinary hit/crit rolls remain enabled in this integration.
	record=equip_source(world,"629",5,1)
	# A new character stands in an original village, a safe zone wider than the
	# 1800 px tried here before: the shared helper looks past it.
	var outside: Vector2=preload("res://tests/active_source_test_positions.gd").combat(world,[Vector2(24,0)])
	check(outside.is_finite() and world.field_map.point_clear(outside,4) and not world.field_map.is_safe(outside),"actual traversable combat position outside safe area")
	world.player.global_position=outside;target.global_position=outside+Vector2(24,0)
	target.melee_accuracy=100000;target.ranged_accuracy=100000;target.magic_accuracy=100000
	target.melee_critical_rate=0;target.ranged_critical_rate=0;target.magic_critical_rate=0
	target.player_hit.connect(world._on_player_hit)
	var defensive_event: bool=false
	for seed: int in range(1000):
		world.hp=world._effective_max_hp();world.rng.seed=seed;COMBAT.fired.clear()
		target.player_hit.emit(target,80,"melee")
		if not COMBAT.fired.is_empty():defensive_event=true;break
	check(defensive_event,"actual NPC hit signal executes source defensive equipment invoke")
	check(COMBAT.summary(record,5).contains("피격 리덕션"),"source defensive effect text reflects its type")
	world._update_hud();await capture("source-equipment-defensive-proc")
	check(world._save_game(true)==OK,"defensive source invoke save")
	# Saved state reloads with the rules Main compiles from the original pack.
	target.queue_free();world.queue_free();await process_frame
	world=(load("res://Main.tscn") as PackedScene).instantiate();root.add_child(world);world.set_process(false);world.save_timer=-100000
	check(QA.enter_game(world,world.job_class),"actual saved class reload without equipment pack")
	if managed_install:
		check(world.patch523_equipment.digest==initial_digest and not world.patch523_equipment.data.is_empty(),"installed private pack restores without environment arguments")
	else:
		check(world.patch523_equipment.data.is_empty(),"private equipment pack genuinely absent in new Main")
	check(not COMBAT.active(world,"defence_flat_reduction").is_empty(),"saved source invoke remains effective after relaunch")
	world.queue_free();await process_frame
	print("PATCH523_EQUIPMENT_INVOKE_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"source_rows":seen}))
	quit(0 if failures.is_empty() else 1)
