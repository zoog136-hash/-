extends SceneTree
## Original class formula tables (ClassLevelDenominator, MaxBonusByCharacterClass)
## drive the player's class terms. CI uses synthetic fixture values only; the
## original values are read at runtime from the installed definitions.
const QA=preload("res://tests/qa_class_selection.gd")
const FORMULA=preload("res://scripts/combat/original_class_formula523.gd")
const BASE508=preload("res://scripts/lineagem_base508.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
func _initialize() -> void:call_deferred("run")
func check(ok: bool,why: String) -> void:
	checks+=1
	if not ok:failures.append(why);print("ORIGINAL_CLASS_FORMULA_FAIL "+why)
func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame
func run() -> void:
	var installed: bool=FORMULA.installed()
	if not installed:
		FORMULA.reset_cache()
		check(FORMULA.level_term(1,"MeleeHit",60)==0 and FORMULA.flat_value(2,"BaseMagicResist")==0 and FORMULA.cap(1,"MeleeCritical")<0,"without the original definitions no class term or cap stands in")
	# Synthetic fixture: class 900 divides by 4 for MagicResist and has a flat base of 7.
	FORMULA.use_fixture({900:{"MagicResist":4.0,"BaseMagicResist":7.0,"MeleeHit":3.0,"MagicHit":99.0,"ZeroType":0.0}})
	check(FORMULA.level_term(900,"MagicResist",61)==15,"level term is floor(level / denominator)")
	check(FORMULA.level_term(900,"MagicHit",60)==0,"a denominator above the level gives 0")
	check(FORMULA.level_term(900,"ZeroType",60)==0 and FORMULA.level_term(900,"Missing",60)==0,"a 0 or missing denominator gives 0")
	check(FORMULA.flat_value(900,"BaseMagicResist")==7,"BaseMagicResist is a flat class value")
	check(FORMULA.level_term(901,"MagicResist",60)==0,"a class without rows gets no term")
	world=load("res://Main.tscn").instantiate();root.add_child(world);await frames(10)
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main/current map enters")
	world.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	var class_id: int=world._original_class_id()
	check(class_id==BASE508.source_class_id(world.job_class),"the world resolves the original ClassID of its class")
	var level_before: int=world.level
	FORMULA.use_fixture({class_id:{"MagicResist":4.0,"BaseMagicResist":7.0}})
	world._stat_memo.clear()
	world.level=40
	var mr40: int=world._effective_mr()
	world._stat_memo.clear()
	world.level=44
	var mr44: int=world._effective_mr()
	check(mr44-mr40==1,"MR rises one point per MagicResist-denominator levels (40→44 with denominator 4)")
	FORMULA.use_fixture({class_id:{"MagicResist":4.0,"BaseMagicResist":0.0}})
	world._stat_memo.clear()
	check(mr44-world._effective_mr()==7,"BaseMagicResist adds its flat class value to MR")
	# Hit, damage and critical: one point per denominator levels, nothing else.
	FORMULA.use_fixture({class_id:{"MeleeHit":3.0,"RangeHit":5.0,"MagicHit":7.0,"MeleeDamage":10.0,"RangeDamage":20.0,"MagicDamage":40.0,"MeleeCritical":10.0}})
	var at: Callable=func(value: int) -> Dictionary:
		world.level=value;world._stat_memo.clear()
		return {"melee_hit":world._melee_accuracy_stat(),"ranged_hit":world._ranged_accuracy_stat(),"magic_hit":world._magic_accuracy_stat(),"melee_damage":world._melee_damage_stat(),"ranged_damage":world._ranged_damage_stat(),"magic_damage":world._magic_damage_stat(),"melee_crit":world._player_critical_rate("melee")}
	var low: Dictionary=at.call(40)
	var high: Dictionary=at.call(60)
	check(high.melee_hit-low.melee_hit==7,"melee hit: floor(60/3)-floor(40/3) = 7 %s→%s"%[low.melee_hit,high.melee_hit])
	check(high.ranged_hit-low.ranged_hit==4,"ranged hit: 12-8 = 4")
	check(high.magic_hit-low.magic_hit==3,"magic hit: 8-5 = 3")
	check(high.melee_damage-low.melee_damage==2 and high.ranged_damage-low.ranged_damage==1 and high.magic_damage-low.magic_damage==0,"damage terms 6-4, 3-2, 1-1 %s %s"%[low,high])
	check(high.melee_crit-low.melee_crit==2,"melee critical: 6-4 = 2")
	FORMULA.use_fixture({})
	var none: Dictionary=at.call(60)
	check(none.melee_hit==high.melee_hit-20 and none.melee_damage==high.melee_damage-6,"without class rows the level adds nothing to hit or damage")
	# Caps: MaxBonusByCharacterClass replaces the TWILIGHT critical clamp.
	FORMULA.use_fixture({class_id:{"MeleeCritical":1.0}},{class_id:{"MeleeCritical|0|0":3.0}})
	var capped: Dictionary=at.call(60)
	check(capped.melee_crit==3,"the class MeleeCritical cap limits critical (%s)"%capped.melee_crit)
	FORMULA.use_fixture({class_id:{"MeleeCritical":1.0}},{class_id:{"MeleeHit|0|0":3.0}})
	var uncapped: Dictionary=at.call(60)
	check(uncapped.melee_crit>3,"a class without a MeleeCritical row is not capped by another type")
	if not installed:
		FORMULA.use_fixture({class_id:{"MeleeCritical":1.0}},{})
		check(at.call(60).melee_crit==uncapped.melee_crit,"without the original definitions no stand-in critical cap applies")
	world.level=level_before
	FORMULA.reset_cache()
	world._stat_memo.clear()
	print("ORIGINAL_CLASS_FORMULA_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"installed":installed}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
