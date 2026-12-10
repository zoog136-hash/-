extends SceneTree
const QA=preload("res://tests/qa_symbol_absolute_world.gd")
var world
var rt
var attacker: TwilightMonster
var checks: int=0
var failures: Array[String]=[]
var evidence: String=""
func canonical(value: Variant) -> Variant:
	if value is float and value==floorf(value):return int(value)
	if value is Array:
		var result: Array=[]
		for item: Variant in value:result.append(canonical(item))
		return result
	if value is Dictionary:
		var result: Dictionary={}
		for key: Variant in value:result[str(key)]=canonical(value[key])
		return result
	return value
func _initialize() -> void:call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);print("SYMBOL_OFFLINE_FAIL "+label)
func frames() -> void:
	for i: int in range(3):await process_frame
func view():return world.hud.workspace.find_child("GrowthView",true,false)
## The original 523 HUD layer (OriginalMainSourceCoordinates), when installed.
func original_layer(shown: bool) -> void:
	var layer: Node=world.hud.find_child("OriginalMainSourceCoordinates",true,false)
	if layer is CanvasItem:layer.visible=shown
## With the installed 523 UI pack, 문양 opens the original 523 symbol window
## (original_ui_symbol_window_test drives that window). After proving that
## route, these checks run the same growth runtime through the TWILIGHT page,
## the 문양 page without the pack UI, mounted explicitly.
func page_after_route() -> void:
	var ui: Variant=world.hud.original_main_ui_controller
	if not (is_instance_valid(ui) and ui.feature_window_available("emblems")):return
	original_layer(true)
	check(ui.feature_window_is_open("emblems") and view()==null,"pack mode routes 문양 to the original 523 window")
	ui.close_feature_windows()
	world.hud._open_window("emblems","문양","");world.hud._mount_growth_view("emblems")
	# The original 523 HUD (its quickslot bar) would sit over this page; a real
	# pack game shows the original window here instead, so hide it meanwhile.
	original_layer(false);await frames()
func tap(button: Control) -> void:
	if button==null:check(false,"missing native button");return
	if view()!=null and view().scroll.is_ancestor_of(button):view().scroll.ensure_control_visible(button);await frames()
	var point: Vector2=button.get_global_transform_with_canvas()*(button.size/2)
	for pressed: bool in [true,false]:
		var event=InputEventScreenTouch.new();event.index=88;event.position=point;event.pressed=pressed;root.push_input(event,true)
	await frames()
func own(rows: Dictionary) -> void:
	var next: Dictionary=rt.empty_state();next.points=10000000
	for id: String in rows:
		var grades: Array=[]
		for g: int in range(1,int(rows[id])+1):grades.append(g)
		next.emblems[id]={"stage":30,"attempts":10,"spent":0,"guaranteed":false,"absolute":0,"absolute_grades":grades}
	check(rt.validate(next).is_empty(),"valid ownership "+str(rows));rt.restore(next);world._invalidate_equipment_static()
	world.player.clear_status_effects()
## The owned magic percent ignore (10) at the actual reduction step
## (skill_service.target_damage): a target percent reduction of 30 acts as
## 20, one of 5 is floored at 0, and nothing is added on a target without one.
func reduction_step_ignore() -> void:
	var status=world.original_skills.status
	var id: int=attacker.get_instance_id()
	check(is_equal_approx(world._damage_reduction_ignore_percent("magic"),10.0),"world sums the owned symbol percent ignore for magic")
	status.debuffs.erase(id)
	var plain: int=world.original_skills.target_damage(1000,attacker,"magic")
	status.debuffs[id]={"life_id":int(attacker.get("life_id")),"remaining":60.0,"values":{"source_magic_reduction_pct":5.0}}
	var low: int=world.original_skills.target_damage(1000,attacker,"magic")
	status.debuffs[id]={"life_id":int(attacker.get("life_id")),"remaining":60.0,"values":{"source_magic_reduction_pct":30.0}}
	var high: int=world.original_skills.target_damage(1000,attacker,"magic")
	status.debuffs.erase(id)
	check(low==plain,"percent ignore 10 floors a 5%% target reduction at 0 and never adds damage (%d/%d)"%[low,plain])
	check(high==maxi(1,int(round(plain*0.8))),"percent ignore 10 turns a 30%% target reduction into 20%% (%d from %d)"%[high,plain])
func incoming(kind: String,context: Dictionary={}) -> int:
	world.hp=10000;rt.combat.last_hit_ms=-1
	var field=world.field_map;world.field_map=null
	attacker._emit_symbol_hit(1000,kind,context)
	world.field_map=field
	check(attacker.symbol_hit_context.is_empty(),"impact context cleared after signal")
	return 10000-world.hp
func dealt() -> int:
	attacker.hp=10000;attacker.dead=false;world.rng.seed=456
	world._deal_successful_player_hit(attacker,1000,false,"melee")
	return 10000-attacker.hp
func capture(label: String) -> void:
	if evidence.is_empty() or DisplayServer.get_name()=="headless":return
	view().scroll.scroll_vertical=0;await frames();await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(evidence.path_join(label+".png"))==OK,"actual capture "+label)
func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):evidence=arg.trim_prefix("--evidence=")
	if not evidence.is_empty():DirAccess.make_dir_recursive_absolute(evidence)
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate();world.set_script(QA);root.add_child(world)
	world.hud.complete_class_selection();world.set_process(false);world.player.set_physics_process(false);world.field_population.set_process(false);world.quickslots=[];world.max_hp=20000
	# Exact symbol reduction arithmetic on a fixed raw hit: the monster damage
	# multiplier (x2, ai_users_test) is not part of what this test checks.
	world.monster_damage_scale=1.0
	for mob: TwilightMonster in world.monsters_root.get_children():mob.set_physics_process(false)
	rt=world.growth;attacker=world.MONSTER_SCENE.instantiate();world.monsters_root.add_child(attacker)
	attacker.setup({"name":"문양 검증","hp":999999,"lv":1,"ac":0,"crit":0},world.player,world,null);attacker.set_physics_process(false);attacker.attack_element="physical"
	attacker.player_hit.connect(world._on_player_hit) # Same signal hookup as Main._spawn_monster.
	# Let the entered HUD (and its original 523 windows) settle, as a player's
	# first menu touch would (symbol_source523_main_ui_test waits the same).
	for i: int in range(5):await process_frame
	# Exact source transactions through the real existing confirmation UI.
	for id: String in ["maphr","paagrio"]:
		own({id:0});world.inventory["축복의 열쇠"]=1000;world.hud.open_growth("emblems");await frames();await page_after_route()
		await tap(view().find_child("GrowthTab_"+id,true,false))
		for g: int in range(1,6):
			var offer: Dictionary=rt.quote("absolute",id,g)
			check(offer.ok,"source quote now usable "+id+str(g))
			if DisplayServer.get_name()!="headless":
				await tap(view().find_child("GrowthAbsolute_absolute"+str(g),true,false));await tap(view().find_child("GrowthConfirm",true,false));await create_timer(1.4).timeout
			else:check(rt.execute("absolute",id,g,int(rt.state.revision)).ok,"headless source purchase")
			check(rt.progress(id).get("absolute_grades",[]).has(g),"source tier acquired "+id+str(g))
		check(world.inventory["축복의 열쇠"]==162,"five tiers consume exact838 keys "+id)
		check(view().find_child("GrowthLocalCombatPolicy",true,false)!=null,"estimate policy shown in native UI")
		view()._refresh();await frames();await capture("symbol523-"+id+"-offline-1280x720")
	# Original PvP rows are PvP-only (user decision 2026-12-10): monster
	# combat never reads them; world._pvp_stat reads them against AI users.
	var before_damage: Dictionary={}
	own({"maphr":1})
	for kind: String in ["melee","ranged","magic"]:before_damage[kind]=incoming(kind)
	var pvp_flat: float=world._pvp_stat("pvp_damage_reduction")
	own({"maphr":2})
	check(world._catalog_stat_sum("pve_damage_reduction")==0 and is_equal_approx(world._pvp_stat("pvp_damage_reduction")-pvp_flat,5.0),"PvP flat5 is PvP-only, not a PvE catalog value")
	for kind: String in before_damage:check(incoming(kind)==before_damage[kind],"PvP flat5 never reduces a monster hit "+kind)
	own({"maphr":4})
	for kind: String in before_damage:before_damage[kind]=incoming(kind)
	var pvp_percent: float=world._pvp_stat("pvp_damage_reduction_pct")
	own({"maphr":5});check(world._catalog_stat_sum("pve_damage_reduction_pct")==0 and is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct")-pvp_percent,2.0),"PvP percent2 is PvP-only, not a PvE percent")
	for kind: String in before_damage:check(incoming(kind)==before_damage[kind],"PvP percent2 never reduces a monster hit "+kind)
	own({"paagrio":0});var stats: Array=[world._melee_damage_stat(),world._ranged_damage_stat(),world._magic_damage_stat()]
	var pvp_out: Array=["melee","ranged","magic"].map(func(kind: String) -> int: return world._pvp_outgoing_bonus(kind))
	own({"paagrio":1});check([world._melee_damage_stat(),world._ranged_damage_stat(),world._magic_damage_stat()]==stats and ["melee","ranged","magic"].map(func(kind: String) -> int: return world._pvp_outgoing_bonus(kind))==[pvp_out[0]+3,pvp_out[1]+3,pvp_out[2]+3],"three PvP damage3 rows apply only against AI users")
	stats=[world._melee_damage_stat(),world._ranged_damage_stat(),world._magic_damage_stat()]
	var ignore_before: Array=["melee","ranged","magic"].map(func(kind: String) -> int: return world._damage_reduction_ignore(kind))
	# Flat reduction ignore is damage-reduction ignore, never damage (user rule
	# 2026-12-10 "everything as in the original"): the damage stats stay and
	# every kind's damage-reduction ignore rises by 5.
	own({"paagrio":2});check([world._melee_damage_stat(),world._ranged_damage_stat(),world._magic_damage_stat()]==stats and ["melee","ranged","magic"].map(func(kind: String) -> int: return world._damage_reduction_ignore(kind))==[ignore_before[0]+5,ignore_before[1]+5,ignore_before[2]+5],"flat ignore5 reuses existing offline extra-damage model")
	var source_spell: Dictionary={"id":"offline_fixture","name":"검증","power":1000,"attack_type":"magic","element":"physical"}
	attacker.hp=10000;attacker.dead=false;world.original_skills.deal_damage(source_spell,attacker)
	# The ignore lowers a target reduction only; this target has none.
	check(10000-attacker.hp==1000+(1 if world._has_hp_absorption() else 0),"actual fixed-power spell on a monster gets no PvP damage3 and no ignore-as-damage")
	own({"shilen":4});var hit: Array=[world._melee_accuracy_stat(),world._ranged_accuracy_stat()]
	own({"shilen":5});check(world._melee_accuracy_stat()==hit[0] and world._ranged_accuracy_stat()==hit[1],"PvP evasion-ignore2 is PvP-only, not PvE accuracy")
	own({"grankain":1});var ordinary: int=incoming("ranged",{"boss_kind":"volley"})
	own({"grankain":2});check(incoming("ranged",{"boss_kind":"volley"})==int(round((ordinary/.9-5)*.9)),"real emitted boss volley context receives estimated rapid-fire flat5")
	var before_charge: int=incoming("melee",{"boss_kind":"charge"})
	own({"grankain":3});check(incoming("melee",{"boss_kind":"charge"})==int(round(before_charge*.72/.9)),"estimated armorbreak mapping applies source18 once to boss charge")
	var d: int=dealt();own({"grankain":4});check(dealt()==d+3,"actual outgoing hit uses configurable death damage-per-point")
	check(incoming("magic",{"boss_kind":"nova"})==1000,"estimated nova10 bypasses source10 own reduction without efficiency")
	own({"grankain":5});check(incoming("magic",{"boss_kind":"nova"})==930,"efficiency7 counters bypass without exceeding own defense")
	rt.combat.last_hit_ms=-1
	check(rt.incoming_damage(1000,false,false,-1,-1,{"now_ms":1000})==900,"first hit has no estimated consecutive bonus")
	check(rt.incoming_damage(1000,false,false,-1,-1,{"now_ms":1500})==810,"within configured window source damp9 applies once")
	check(rt.incoming_damage(1000,false,false,-1,-1,{"now_ms":2501})==900,"consecutive bonus expires at exact configured boundary")
	# Percent ignore is never damage (2026-12-10): it is taken off the target's
	# percent reduction at the reduction step (world._damage_reduction_ignore_percent).
	own({"einhasad":2});check(rt.combat.outgoing(1000,"magic")==1000 and is_equal_approx(rt.combat.reduction_ignore_percent("magic"),10.0),"source ignore total10 reaches the reduction step, not outgoing damage")
	reduction_step_ignore()
	own({"shilen":1})
	for kind: String in ["melee","ranged","magic"]:check(rt.combat.outgoing(1000,kind)==1000 and is_equal_approx(rt.combat.reduction_ignore_percent(kind),2.0),"source style-specific ignore2 remains separate "+kind)
	# Native veil uses raw InvokeOption15333's defensive flat300 and total7%.
	var seed: int=0;var probe:=RandomNumberGenerator.new()
	for candidate: int in range(10000):
		probe.seed=candidate;probe.randf()
		if probe.randf()<.07:seed=candidate;break
	world.rng.seed=seed
	check(incoming("magic")==700 and rt.combat.veil_fired,"actual incoming contact rolls native veil7 and consumes native reduction300")
	check(int(rt.source523.data.veil_invoke.option.ID)==15333 and int(rt.source523.data.veil_invoke.option.Param1)==300,"native invoke source identity retained")
	var all: Dictionary={}
	for id: String in rt.source523.data.emblems:all[id]=5
	own(all);check(world._save_game(true)==OK,"all35 valid owned groups save with native and local policies separate")
	var state: Dictionary=rt.state.duplicate(true);world._load_game(true);world.set_process(false);world.field_population.set_process(false)
	check(canonical(rt.state)==canonical(state),"real load preserves all35 groups and ledger")
	var file_sha: String=FileAccess.get_sha256(world.save_path());var inv: Dictionary=world.inventory.duplicate(true)
	own({"grankain":1});world._save_game(true);file_sha=FileAccess.get_sha256(world.save_path());state=rt.state.duplicate(true)
	world.equipment_collections.test_save_writer=func(_p: String,_d: Dictionary) -> Error:return ERR_CANT_CREATE
	check(not rt.execute("absolute","grankain",2,int(rt.state.revision)).ok and rt.state==state and world.inventory==inv and FileAccess.get_sha256(world.save_path())==file_sha,"estimated-tier save failure preserves currency, ownership, inventory and file")
	world.equipment_collections.test_save_writer=Callable()
	rt.Combat.policy.estimates_enabled=false;rt._rebuild()
	check(not rt.quote("absolute","grankain",2).ok and rt.combat.outgoing(1000,"melee")==1000 and rt.combat.reduction_ignore_percent("melee")==0.0,"configured opt-out blocks new estimated acquisition and execution")
	check(rt.validate(state).is_empty(),"opt-out never invalidates or deletes existing ownership")
	rt.Combat.policy.estimates_enabled=true;rt._rebuild()
	world.hud.open_growth("emblems");await frames();await page_after_route();await tap(view().find_child("GrowthTab_grankain",true,false))
	await capture("symbol523-estimate-policy-1280x720")
	print("SYMBOL_OFFLINE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name()}))
	world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
