extends SceneTree
## 강화 단계 공격 발동: 무기 기반 추가 피해 (Attack_Spell rows whose spell the
## baked executor cannot run): 앨리스(양손검) #179094 +0 rolls 미티어 스트라이크
## (에이션트) #60384 at 5% (option 7844, Param4 main target only): 74 + 1d1 +
## a weapon roll, on the target and every monster within 4 cells. Checked on
## the actual Main through the world on_hit trigger: it fires on the main
## target, hits a nearby monster too, never answers a splash hit, and stops
## after unequipping. Without the original definition ZIP only the static
## rules are checked.
const A = preload("res://scripts/crafting/enchant_attack_spell523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ALICE := 179094
const OPTION := 7844
const METEOR := 60384
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ENCHANT_ATTACK_SPELL523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	var base: Dictionary = {"ID":1,"InvokeOptionTypeID":1,"AttackTypeID":0,"BySpellAttack":false,"Param1":0,"Param2":0,"Param3":0,"Param4":false,"Param5":false,"Param6":0}
	check(not A.supplemental(base), "a row without Param4/Param5 belongs to the baked projection")
	var stacked: Dictionary = base.duplicate(); stacked.Param3 = 4302; stacked.Param4 = true
	check(not A.supplemental(stacked), "Param3 (no stacking) rows stay out")
	var learned: Dictionary = base.duplicate(); learned.Param6 = 5; learned.Param5 = true
	check(not A.supplemental(learned), "Param6 (learned spell) rows stay out")
	if SOURCE.not_installed(): return
	var meteor: Dictionary = A.spell(METEOR)
	check(meteor.get("weapon") == true and int(meteor.get("base", 0)) == 74 and int(meteor.get("radius", 0)) == 4 and meteor.get("kind") == "melee", "미티어 스트라이크: 74 + 1d1 + weapon roll, radius 4 (base %d radius %d)" % [int(meteor.get("base",0)), int(meteor.get("radius",0))])
	var chaser: Dictionary = A.spell(31562)
	check(chaser.get("weapon") == true and int(chaser.get("base", 0)) == 200 and int(chaser.get("radius", 0)) == 0, "집행검 확률 추타: 200 + 1d1 + weapon roll, single target")
	var ruin: Dictionary = A.spell(119581)
	check(int(ruin.get("hp_rate", 0)) == 2000 and int(ruin.get("hp_min", 0)) == 240 and int(ruin.get("hp_max", 0)) == 360, "루인 크래시: HP part 0.2%% within 240..360")
	check(A.spell(120121).get("kind") == "magic" and A.spell(120121).get("weapon") == false, "루인 스피어: magic, no weapon roll")
	check(A.spell(119571).is_empty(), "[안씀] spells stay out")
	check(A.spell(119701).is_empty() and A.spell(58972).is_empty(), "buff-removal and stack-debuff spells are not weapon damage")
	check(not A.supplemental(SOURCE.row("InvokeOption", 11)), "a baked numeric invoke is not this owner's")

func wear(world: Node, id: int) -> String:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false), "grant #%d (%s)" % [id,str(staged.get("error",""))]): return ""
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var physical: String = ""
	for key: String in world.item_instances: physical = key
	world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
	world._invalidate_equipment_static()
	return physical if check(world._is_instance_equipped(physical), "#%d is worn" % id) else ""

func swing(world: Node, actor: TwilightMonster, near: TwilightMonster, count: int, main_target: bool) -> Dictionary:
	var fired: int = 0; var damage: int = 0; var options: Dictionary = {}; var targets: int = 0; var near_damage: int = 0
	world.rng.seed = 523
	for i: int in count:
		world.skill_cooldowns.clear(); world.hp = maxi(world.hp, 1000)
		actor.hp = actor.max_hp; near.hp = near.max_hp
		world._try_trigger_passives("on_hit", actor, "melee", main_target, false)
		near_damage += near.max_hp - near.hp
		for entry: Dictionary in A.fired:
			fired += 1; options[entry.option] = true
			damage += int(entry.damage); targets = maxi(targets, int(entry.targets))
	return {"fired":fired,"damage":damage,"options":options.keys(),"targets":targets,"near_damage":near_damage}

func monster(world: Node, offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate(); world.monsters_root.add_child(actor)
	actor.setup({"name":"대상","hp":100000000,"atk":1,"speed":0,"drop":[]},world.player,world,null)
	actor.set_process(false); actor.set_physics_process(false); actor.max_hp = 100000000; actor.hp = actor.max_hp
	actor.global_position = world.player.global_position + offset
	return actor

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world.level = 100
	var rows: Array = A.item_options(ALICE, 0, 1)
	check(rows.size() == 1 and int(rows[0].option.ID) == OPTION and int(rows[0].option.Param1) == METEOR and int(rows[0].probability) == 50000, "앨리스(양손검) +0: 미티어 스트라이크 5%% row (%s)" % JSON.stringify(rows.map(func(r): return [int(r.option.ID), int(r.probability)])))
	var physical: String = wear(world, ALICE)
	if physical.is_empty(): return
	check(A.active(world).size() == 1, "worn: one supplemental invoke")
	world._clear_monsters()
	var actor: TwilightMonster = monster(world, Vector2(1, 0))
	var near: TwilightMonster = monster(world, Vector2(33, 0))
	var main: Dictionary = swing(world, actor, near, 400, true)
	check(main.fired >= 8 and main.fired <= 40 and main.options == [OPTION] and main.damage > 0, "main-target hits: ~5%% 미티어 스트라이크 with damage (%s)" % JSON.stringify(main))
	check(main.targets == 2 and main.near_damage > 0, "the meteor also hits the monster next to the target")
	var splash: Dictionary = swing(world, actor, near, 400, false)
	check(splash.fired == 0, "Param4: never on a non-main target (%s)" % JSON.stringify(splash))
	evidence = {"main":main,"splash":splash}
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(A.active(world).is_empty(), "unequipped: no supplemental invoke")
	var after: Dictionary = swing(world, actor, near, 100, true)
	check(after.fired == 0, "unequipped: nothing fires")
	actor.queue_free(); near.queue_free()
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("ENCHANT_ATTACK_SPELL523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original enchant attack spell rows and runtime")))
	quit(0 if failures.is_empty() else 1)
