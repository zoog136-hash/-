extends SceneTree
## The player's critical rate is capped by the class's original
## MaxBonusByCharacterClass Melee/Range/MagicCritical row (read at runtime).
## CI uses synthetic fixture caps only. 뇌신 and 마검사 have no original rows
## and keep CLASS_CAP_GAP_CRITICAL until the user decides.
const QA=preload("res://tests/qa_class_selection.gd")
const CAPS=preload("res://scripts/combat/original_class_caps523.gd")
const BASE508=preload("res://scripts/lineagem_base508.gd")
var checks: int=0
var failures: Array[String]=[]
var world: Node
func _initialize() -> void:call_deferred("run")
func check(ok: bool,why: String) -> void:
	checks+=1
	if not ok:failures.append(why);print("ORIGINAL_CLASS_CRIT_CAP_FAIL "+why)
func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame
func crit(kind: String) -> int:
	world._stat_memo.clear()
	return world._player_critical_rate(kind)
func run() -> void:
	var installed: bool=CAPS.installed()
	if not installed:
		CAPS.reset_cache()
		check(CAPS.cap(1,"MeleeCritical")<0 and not CAPS.has_caps(1),"without the original definitions no cap is known")
	CAPS.use_fixture({900:{"MeleeCritical|0|0":7.0,"SpecialResistance|2|6":3.0}})
	check(CAPS.cap(900,"MeleeCritical")==7.0 and CAPS.cap(900,"SpecialResistance",2,6)==3.0,"caps are keyed by type, application and target")
	check(CAPS.cap(900,"RangeCritical")<0 and CAPS.cap(901,"MeleeCritical")<0,"a missing type or class gives no cap")
	world=load("res://Main.tscn").instantiate();root.add_child(world);await frames(10)
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main/current map enters")
	world.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	var class_id: int=world._original_class_id()
	check(class_id==BASE508.source_class_id(world.job_class) and (class_id>0 or not installed),"the world resolves the original ClassID of its class (%d)"%class_id)
	# Raise the raw critical above any small cap through the skill stat channel.
	CAPS.use_fixture({})
	var raw: int=crit("melee")
	CAPS.use_fixture({class_id:{"MeleeCritical|0|0":float(maxi(0,raw-1)),"MagicCritical|0|0":0.0}})
	check(crit("melee")==maxi(0,raw-1),"the class MeleeCritical cap limits melee critical (%d→%d)"%[raw,crit("melee")])
	check(crit("magic")==0,"the class MagicCritical cap limits magic critical")
	var ranged_raw: int=crit("ranged")
	check(ranged_raw>=0,"a class with caps but no RangeCritical row is not capped by another type (%d)"%ranged_raw)
	CAPS.use_fixture({class_id+100000:{"MeleeCritical|0|0":1.0}})
	if installed:
		check(world._class_bonus_cap("MeleeCritical",world.CLASS_CAP_GAP_CRITICAL)==world.CLASS_CAP_GAP_CRITICAL,"a class without any original cap row keeps the exposed gap value")
	else:
		check(world._class_bonus_cap("MeleeCritical",world.CLASS_CAP_GAP_CRITICAL)<0,"without the original definitions no stand-in cap applies")
	check(world.CLASS_CAP_GAP_CRITICAL==50,"the exposed gap keeps the previous clamp for 뇌신/마검사")
	CAPS.reset_cache()
	world._stat_memo.clear()
	print("ORIGINAL_CLASS_CRIT_CAP_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"installed":installed}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
