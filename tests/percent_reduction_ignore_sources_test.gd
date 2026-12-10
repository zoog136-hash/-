extends SceneTree
## Original Ignore*DamageReductionPercent from equipment (지배의 룬 #226348),
## equipped cards, card collections and the monster book lowers only the hit
## target's percent reduction at the reduction step, floored at 0, and never
## adds damage (user decision 2026-12-10). PVEPierceDamageReductionPercent
## (DescData "PVE 대미지 증가") is a damage increase against monsters only.
const QA=preload("res://tests/qa_class_selection.gd")
const ITEM=preload("res://scripts/loot/current523_native_item_projection.gd")
const CARD=preload("res://scripts/cards/active_card_options523.gd")
const BOOK=preload("res://scripts/monsterbook/monsterbook523_runtime.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
func _initialize() -> void:call_deferred("run")
func check(ok: bool,why: String) -> void:
	checks+=1
	if not ok:failures.append(why);print("PERCENT_IGNORE_FAIL "+why)
func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame
func cards(values: Dictionary) -> void:
	world.card_collections.current_revision()
	world.card_collections.totals=values
	world.equipment_records_dirty=true;world.equipment_effects_dirty=true
func equipped(records: Array[Dictionary]) -> void:
	world._all_equipped_records()
	world.equipment_records_cache=records
	world.equipment_records_dirty=false;world.equipment_effects_dirty=true
func run() -> void:
	var names: Array[String]=["IgnoreDamageReductionPercent","IgnoreMeleeDamageReductionPercent","IgnoreRangeDamageReductionPercent","IgnoreMagicDamageReductionPercent"]
	for name: String in names:
		var field: String=str(ITEM.TYPED.get(name,[""])[0])
		check(field.ends_with("reduction_ignore_pct"),"equipment %s -> percent reduction ignore (%s)"%[name,field])
		check(str(CARD.PERCENT.get(name,"")).ends_with("reduction_ignore_pct"),"equipped card %s -> percent reduction ignore"%name)
		check(str(BOOK.EXTRA_MAP.get(name,"")).ends_with("reduction_ignore_pct"),"monster book %s -> percent reduction ignore"%name)
	for map: Dictionary in [CARD.PERCENT,BOOK.EXTRA_MAP]:
		check(str(map.get("PVEPierceDamageReductionPercent",""))=="pve_damage_amp_pct","PVE 대미지 증가 keeps its own PvE-only field")
	world=load("res://Main.tscn").instantiate();root.add_child(world);await frames(10)
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main/current map enters")
	world.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	world.field_population.set_process(false)
	for actor: Node in world.monsters_root.get_children():actor.set_process(false);actor.set_physics_process(false)
	var target: TwilightMonster=load("res://scenes/Monster.tscn").instantiate();world.monsters_root.add_child(target)
	target.setup({"name":"percent ignore actor","lv":1,"hp":1000000,"atk":3,"ac":0,"mr":0,"sprite_id":"","exp":0},world.player,world,null)
	target.set_process(false);target.set_physics_process(false);target.armor_class=0;target.dead=false
	var status=world.original_skills.status
	var id: int=target.get_instance_id()
	cards({});equipped([])
	var base: Dictionary={}
	for kind: String in ["melee","ranged","magic"]:base[kind]=world._damage_reduction_ignore_percent(kind)
	equipped([{"reduction_ignore_pct":3.0,"melee_reduction_ignore_pct":8.0}])
	check(is_equal_approx(world._damage_reduction_ignore_percent("melee")-base.melee,11.0) and is_equal_approx(world._damage_reduction_ignore_percent("ranged")-base.ranged,3.0),"equipment generic and typed percent ignore are scoped and summed once")
	equipped([])
	cards({"damage_reduction_ignore:percent":10,"magic_reduction_ignore:percent":20})
	check(is_equal_approx(world._damage_reduction_ignore_percent("magic")-base.magic,30.0) and is_equal_approx(world._damage_reduction_ignore_percent("melee")-base.melee,10.0),"card collection percent ignore reaches the reduction step")
	check(world.card_collections.damage_amplification("magic",false)==0.0,"card collection percent ignore is never damage amplification")
	# Reduction step: 25 points of ignore against a 30% target reduction leaves 5%,
	# and against a 5% reduction floors at 0 without adding damage.
	cards({"damage_reduction_ignore:percent":25})
	status.debuffs.erase(id)
	var plain: int=world.original_skills.target_damage(1000,target,"melee")
	status.debuffs[id]={"life_id":int(target.get("life_id")),"remaining":60.0,"values":{"source_melee_reduction_pct":5.0}}
	var low: int=world.original_skills.target_damage(1000,target,"melee")
	status.debuffs[id]={"life_id":int(target.get("life_id")),"remaining":60.0,"values":{"source_melee_reduction_pct":30.0+base.melee}}
	var high: int=world.original_skills.target_damage(1000,target,"melee")
	status.debuffs.erase(id)
	check(low==plain,"ignore floors a smaller target reduction at 0, never extra damage (%d/%d)"%[low,plain])
	check(high==maxi(1,int(round(plain*0.95))),"ignore 25 turns a 30%% reduction into 5%% (%d from %d)"%[high,plain])
	# Outgoing hit: percent ignore adds nothing; PVE 대미지 증가 only vs monsters.
	var service=world.original_skills
	world.original_skills=null
	cards({"damage_reduction_ignore:percent":25,"melee_reduction_ignore:percent":20})
	var hp: int=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	var ignore_only: int=hp-target.hp
	cards({})
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	check(ignore_only==hp-target.hp,"percent ignore never changes outgoing damage (%d/%d)"%[ignore_only,hp-target.hp])
	var plain_hit: int=hp-target.hp
	cards({"pve_damage_amplification:percent":5})
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	check(hp-target.hp==int(round(plain_hit*1.05)),"PVE 대미지 증가 applies against a monster (%d from %d)"%[hp-target.hp,plain_hit])
	check(world.card_collections.damage_amplification("melee",true)==0.0,"PVE 대미지 증가 never applies against an AI user")
	equipped([{"pve_damage_amp_pct":4.0}])
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	check(hp-target.hp==int(round(plain_hit*1.09)),"equipped PVE 대미지 증가 joins the PvE amplification (%d)"%(hp-target.hp))
	target.set_meta("is_player_combatant",true)
	cards({});equipped([{"pve_damage_amp_pct":4.0}])
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	var vs_player: int=hp-target.hp
	equipped([])
	hp=target.hp;world._deal_successful_player_hit(target,100,false,"melee")
	check(vs_player==hp-target.hp,"equipped PVE 대미지 증가 is not applied to a player combatant (%d/%d)"%[vs_player,hp-target.hp])
	target.remove_meta("is_player_combatant")
	world.original_skills=service
	cards({});equipped([])
	print("PERCENT_IGNORE_SOURCES_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
