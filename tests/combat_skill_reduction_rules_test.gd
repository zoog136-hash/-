extends SceneTree
## Combat audit group B (2026-12-10), skills:
## 1. Original InvokeOptionType 4/18 …AfterReduction scales the hit AFTER the
##    target's reduction; Attack_DamageScale stays before it.
## 2. A PvP passive row (PVPDamageReduction) keeps its PvP stat and never
##    reduces a monster's hit; PvE values never reduce an AI user's hit.
## 3. Typed percent reductions (Melee/Range/Magic) apply only to their own
##    attack kind; PVEDamageReductionPercent only against monsters.
## 4. The player's own SpellClass flags IgnoreMagicResistance /
##    IgnoreDamageReductionCalculation / IgnoreCalculateReductionPercent.
## Synthetic receivers and invokes, actual Main runtime; no original pack.
const QA=preload("res://tests/qa_class_selection.gd")
const SERVICE=preload("res://scripts/skills/skill_service.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
func _initialize() -> void:call_deferred("run")
func check(ok: bool,why: String) -> void:
	checks+=1
	if not ok:failures.append(why);print("COMBAT_SKILL_RULES_FAIL "+why)
func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame
func approx(stats: Dictionary, invokes: Array=[]) -> void:
	var catalog=world.original_skills.catalog
	catalog.stat("_index")
	catalog.static_stat_totals.clear()
	catalog.static_stat_totals.merge(stats)
	catalog.approx_invokes.clear()
	for invoke: Dictionary in invokes:catalog.approx_invokes.append(invoke)
	world.original_skills.invokes._signature = "" # the list changed under the same learning state
func hit(target: TwilightMonster) -> int:
	var hp: int=target.hp
	world._deal_successful_player_hit(target,100,false,"melee",true,false,{},true)
	return hp-target.hp
func run() -> void:
	# 1. Static contract.
	check(SERVICE.after_reduction_skill_ids().has("lm_3728e0e8b8a822aa"),"룬 블로우 (InvokeOption 17002 Attack_DamageScaleAfterReduction) is an after-reduction amplify")
	check(SERVICE.invoke_after_reduction({"option_type":"Attack_ConditionDamageScaleAfterReduction"}) and not SERVICE.invoke_after_reduction({"option_type":"Attack_DamageScale"}),"only the …AfterReduction types are after reduction")
	world=load("res://Main.tscn").instantiate();root.add_child(world);await frames(10)
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main/current map enters")
	world.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	world.field_population.set_process(false)
	for actor: Node in world.monsters_root.get_children():actor.set_process(false);actor.set_physics_process(false)
	var target: TwilightMonster=load("res://scenes/Monster.tscn").instantiate();world.monsters_root.add_child(target)
	target.setup({"name":"skill rules actor","lv":1,"hp":10000000,"atk":3,"ac":0,"mr":0,"sprite_id":"","exp":0},world.player,world,null)
	target.set_process(false);target.set_physics_process(false);target.armor_class=0;target.dead=false
	var service=world.original_skills
	var status=service.status
	var attack: Dictionary=service.attack_context("melee",false,true,true)
	var after: Dictionary={"kind":"amplify","option_type":"Attack_DamageScaleAfterReduction","chance":1.0,"multiplier":3.0,"attack_kinds":["melee"],"by_spell":false,"skill_id":"t_after"}
	var before: Dictionary=after.duplicate();before.option_type="Attack_DamageScale";before.skill_id="t_before"
	approx({},[after])
	check(service.outgoing_damage(100,attack)==100 and is_equal_approx(service.after_reduction_multiplier(attack),3.0),"AfterReduction scale is not applied before reduction, only after")
	approx({},[before])
	check(service.outgoing_damage(100,attack)==300 and is_equal_approx(service.after_reduction_multiplier(attack),1.0),"Attack_DamageScale stays before reduction")
	# Full hit against a target with flat reduction 40.
	status.debuffs[target.get_instance_id()]={"life_id":int(target.get("life_id")),"remaining":600.0,"sources":{},"values":{"reduction":40.0}}
	approx({},[])
	var plain: int=hit(target)
	approx({},[after])
	var scaled_after: int=hit(target)
	approx({},[before])
	var scaled_before: int=hit(target)
	check(plain>0 and absi(scaled_after-plain*3)<=1,"after-reduction ×3 triples the reduced hit (%d from %d)"%[scaled_after,plain])
	check(scaled_before>scaled_after,"a before-reduction ×3 loses less to the flat reduction than after (%d vs %d)"%[scaled_before,scaled_after])
	status.debuffs.erase(target.get_instance_id())
	# 2. PvP / PvE passive reductions on incoming hits.
	var attacker: TwilightMonster=target
	approx({})
	var base_monster: int=service.incoming_damage(attacker,"melee",1000)
	approx({"pveDamageReduction":7.0,"pvpDamageReduction":4.0})
	check(service.incoming_damage(attacker,"melee",1000)==base_monster-7,"PvE passive reduction applies to a monster's hit, the PvP one does not")
	check(is_equal_approx(service.stat("pvpDamageReduction"),4.0),"the PvP passive keeps its own stat for world._pvp_stat (AI users only)")
	attacker.set_meta("is_player_combatant",true)
	approx({})
	var base_player: int=service.incoming_damage(attacker,"melee",1000)
	approx({"pveDamageReduction":7.0})
	check(service.incoming_damage(attacker,"melee",1000)==base_player,"PvE passive reduction never reduces an AI user's hit")
	attacker.remove_meta("is_player_combatant")
	# 3. Typed and PvE-only percent reductions.
	approx({"receivedReductionPct":10.0,"receivedMeleeReductionPct":20.0,"receivedRangedReductionPct":3.0,"receivedMagicReductionPct":2.0,"receivedPveReductionPct":5.0})
	check(is_equal_approx(service.received_reduction_percent("melee",false),35.0),"melee hit: general + melee + PvE")
	check(is_equal_approx(service.received_reduction_percent("ranged",false),18.0),"ranged hit: general + ranged + PvE, no melee")
	check(is_equal_approx(service.received_reduction_percent("magic",true),12.0),"AI user's magic hit: general + magic, no PvE")
	approx({"receivedReductionPct":95.0})
	check(is_equal_approx(service.received_reduction_percent("melee",false),80.0),"the existing 80% cap is kept (original caps are group C)")
	approx({})
	# 4. The skill's own SpellBonus calculation flags.
	target.magic_resistance=1000
	var skill: Dictionary={"id":"t_magic","attack_type":"magic"}
	var resisted: float=service.hit_chance(skill,target)
	skill["source_spell_ignores"]={"magic_resistance":true}
	check(service.hit_chance(skill,target)>resisted,"IgnoreMagicResistance: MR no longer lowers the hit (%.3f > %.3f)"%[service.hit_chance(skill,target),resisted])
	target.magic_resistance=0
	status.debuffs[target.get_instance_id()]={"life_id":int(target.get("life_id")),"remaining":600.0,"sources":{},"values":{"reduction":40.0,"source_magic_reduction_pct":50.0}}
	var reduced: int=service.target_damage(1000,target,"magic")
	var no_percent: int=service.target_damage(1000,target,"magic",0.0,0,true)
	check(reduced<no_percent and no_percent<1000,"IgnoreCalculateReductionPercent skips only the percent stage (%d < %d < 1000)"%[reduced,no_percent])
	var hp: int=target.hp
	world._deal_successful_player_hit(target,100,false,"magic",true,true,{})
	var with_reduction: int=hp-target.hp
	hp=target.hp
	world._deal_successful_player_hit(target,100,false,"magic",true,true,{"ignore_damage_reduction":true})
	check(hp-target.hp>with_reduction,"IgnoreDamageReductionCalculation skips the target reduction stage (%d > %d)"%[hp-target.hp,with_reduction])
	status.debuffs.erase(target.get_instance_id())
	print("COMBAT_SKILL_RULES_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
