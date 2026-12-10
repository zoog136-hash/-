extends SceneTree
## Reduction and evasion ignores are never damage or accuracy (decision a-2,
## 2026-12-10). A flat reduction ignore (learned skill referenceReductionIgnore,
## the fear-conditional Pierce*DamageReduction) lowers the hit target's flat
## reduction at the reduction step, never below 0: a target with no reduction
## takes nothing extra. An evasion ignore (PierceMeleeEvasion /
## PierceRangeEvasion from equipment, growth, item buffs, card collections and
## learned skills) lowers the target's DG/ER at the avoidance step, never below
## 0: a target with no evasion is hit exactly as before, and accuracy is unchanged.
const QA=preload("res://tests/qa_class_selection.gd")
const COMBAT=preload("res://scripts/crafting/patch523_equipment_combat.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
func _initialize() -> void:call_deferred("run")
func check(ok: bool,why: String) -> void:
	checks+=1
	if not ok:failures.append(why);print("IGNORE_SEMANTICS_FAIL "+why)
func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame
func equipped(records: Array[Dictionary]) -> void:
	world._all_equipped_records()
	world.equipment_records_cache=records
	world.equipment_records_dirty=false;world.equipment_effects_dirty=true
func cards(values: Dictionary) -> void:
	world.card_collections.current_revision()
	world.card_collections.totals=values
	world.equipment_records_dirty=true;world.equipment_effects_dirty=true
func debuff(target: TwilightMonster,values: Dictionary) -> void:
	var status=world.original_skills.status
	if values.is_empty():status.debuffs.erase(target.get_instance_id());return
	status.debuffs[target.get_instance_id()]={"life_id":int(target.get("life_id")),"remaining":60.0,"values":values}
func run() -> void:
	world=load("res://Main.tscn").instantiate();root.add_child(world);await frames(10)
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main/current map enters")
	world.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	world.field_population.set_process(false)
	for actor: Node in world.monsters_root.get_children():actor.set_process(false);actor.set_physics_process(false)
	var target: TwilightMonster=load("res://scenes/Monster.tscn").instantiate();world.monsters_root.add_child(target)
	target.setup({"name":"ignore semantics actor","lv":1,"hp":1000000,"atk":3,"ac":0,"mr":0,"sprite_id":"","exp":0},world.player,world,null)
	target.set_process(false);target.set_physics_process(false);target.armor_class=0;target.dead=false
	var skills=world.original_skills
	cards({});equipped([]);debuff(target,{})
	# --- Flat reduction ignore at the reduction step -------------------------
	var plain: int=skills.target_damage(1000,target,"melee")
	check(skills.target_damage(1000,target,"melee",0.0,9)==plain,"a flat ignore adds no damage against a target with no reduction (%d)"%plain)
	debuff(target,{"reduction":6})
	var reduced: int=skills.target_damage(1000,target,"melee")
	check(reduced==plain-6,"the target's own flat reduction 6 applies (%d from %d)"%[reduced,plain])
	check(skills.target_damage(1000,target,"melee",0.0,4)==plain-2,"ignore 4 against reduction 6 leaves 2")
	check(skills.target_damage(1000,target,"melee",0.0,9)==plain,"ignore 9 against reduction 6 floors at 0, never extra damage")
	debuff(target,{})
	# The fear-conditional ignore is a reduction-step amount, not damage.
	var hp: int=target.hp
	world.original_skills=null
	world._deal_successful_player_hit(target,100,false,"melee")
	var no_skills_hit: int=hp-target.hp
	target.apply_fear(10,world.player.global_position)
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	check(hp-target.hp==no_skills_hit,"a feared target takes no extra outgoing damage from the fear-conditional ignore (%d/%d)"%[hp-target.hp,no_skills_hit])
	target.fear_remaining=0
	world.original_skills=skills
	check(not (COMBAT as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.name)=="fear_flat_ignore"),"the retired fear-as-damage consumer is gone")
	# --- Evasion ignore at the avoidance step ---------------------------------
	equipped([])
	var base_ignore: int=world._evasion_ignore("melee")
	var melee_hit: int=world._melee_accuracy_stat()
	var ranged_hit: int=world._ranged_accuracy_stat()
	equipped([{"melee_evasion_ignore":7.0,"ranged_evasion_ignore":3.0}])
	check(world._melee_accuracy_stat()==melee_hit and world._ranged_accuracy_stat()==ranged_hit,"equipped evasion ignore is not accuracy")
	check(world._evasion_ignore("melee")-base_ignore==7 and world._evasion_ignore("magic")==0,"equipped evasion ignore reaches the avoidance step, melee/ranged only")
	var ignore: int=world._evasion_ignore("melee")
	check(world._avoidance_after_evasion_ignore(0,"melee")==0,"no evasion stays 0")
	check(world._avoidance_after_evasion_ignore(-4,"melee")==-4,"a negative evasion is left alone")
	check(world._avoidance_after_evasion_ignore(ignore-2,"melee")==0,"a smaller evasion floors at 0")
	check(world._avoidance_after_evasion_ignore(ignore+20,"melee")==20,"a larger evasion is lowered by the ignore")
	# Hit chance: with no target evasion the ignore changes nothing; with DG it helps.
	equipped([])
	var chance_plain: float=skills.physical_hit_chance(60,target,"melee")
	equipped([{"melee_evasion_ignore":7.0}])
	var chance_ignored: float=skills.physical_hit_chance(60,target,"melee")
	check(is_equal_approx(chance_plain,chance_ignored),"a 0-evasion target gets no extra hit from the ignore (%.4f/%.4f)"%[chance_plain,chance_ignored])
	debuff(target,{"dg":30})
	var chance_dg_ignored: float=skills.physical_hit_chance(60,target,"melee")
	equipped([])
	var chance_dg: float=skills.physical_hit_chance(60,target,"melee")
	check(chance_dg_ignored>=chance_dg,"the ignore lowers a positive DG (%.4f >= %.4f)"%[chance_dg_ignored,chance_dg])
	debuff(target,{})
	# Card collection evasion ignore joins the same helper.
	cards({"ranged_evasion_ignore:flat":5})
	check(world._evasion_ignore("ranged")-world._evasion_ignore("melee")>=5 and world._ranged_accuracy_stat()==ranged_hit,"card collection evasion ignore reaches the avoidance step, not accuracy")
	cards({});equipped([])
	# Pack only: one learned original skill whose passive carries
	# PierceMeleeEvasion raises world._evasion_ignore("melee"), not accuracy.
	var catalog=skills.catalog;var pick: Dictionary={}
	for key: String in catalog.source523.profiles:
		var record: Dictionary=catalog.record_for(key)
		var spec: Variant=record.get("source_approx523")
		if not spec is Dictionary or not str(spec.get("rows",[])).contains("meleeEvasionIgnore"):continue
		if not spec.get("weapons",[]).is_empty() or not spec.get("requires",[]).is_empty():continue
		pick=record;break
	if pick.is_empty():
		print("IGNORE_SEMANTICS_SKILL_EVASION ",JSON.stringify({"skipped":"no learned original PierceMeleeEvasion passive in this run (no pack)"}))
	else:
		var saved: Array=[catalog.learned.duplicate(true),world.job_class,world.level]
		world.job_class=str(pick["class"]);world.level=99;catalog.learned.clear();catalog.revision+=1
		var before: int=world._evasion_ignore("melee");var hit_before: int=world._melee_accuracy_stat()
		catalog.learned[str(pick.id)]=1;catalog.revision+=1
		var after: int=world._evasion_ignore("melee");var hit_after: int=world._melee_accuracy_stat()
		print("IGNORE_SEMANTICS_SKILL_EVASION ",JSON.stringify({"skill":str(pick.name),"id":str(pick.id),"class":str(pick["class"]),"evasion_ignore_melee":[before,after],"melee_accuracy":[hit_before,hit_after]}))
		check(after>before and hit_after==hit_before,"learned original PierceMeleeEvasion passive raises the melee evasion ignore, not accuracy (%d -> %d)"%[before,after])
		catalog.learned=saved[0];world.job_class=saved[1];world.level=saved[2];catalog.revision+=1
	print("IGNORE_SEMANTICS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
