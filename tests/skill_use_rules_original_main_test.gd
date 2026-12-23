extends SceneTree
## Rules of using learned original skills on actual Main in a hunting field:
##  - AUTO healing casts below its HP limit and spends its MP, and keeps the MP
##    of a healthy character;
##  - an attack ends invisibility;
##  - 턴 언데드 is refused on the living without spending MP, and on an undead
##    it either kills at once or is resisted, for one MP cost;
##  - a dash (플래시) carries the character to the target and its hit lands
##    there, never at the start.
## Needs the original 523 tables.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const FULL_HEAL := "lm_81c8985fec94cf55" # 마법사 풀 힐
const INVISIBLE := "lm_19edb16ff7370abe" # 마법사 인비지블리티
const TURN_UNDEAD := "lm_e35a5e1482fc0950" # 마법사 턴 언데드
const FLASH := "lmref_f7afaf54afcbb439" # 뇌신 플래시
var checks: int = 0
var failures: Array[String] = []
var world: TwilightWorld

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_USE_RULES_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "SKILL_USE_RULES_RESULT", "original skills on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if check(await enter("마법사"), "actual Main as 마법사 in a hunting field"):
		await auto_heal()
		stealth()
		turn_undead()
	if check(await enter("뇌신"), "actual Main as 뇌신 in a hunting field"): await dash()
	print("SKILL_USE_RULES_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func enter(job: String) -> bool:
	if not QA.enter_game(world, job): return false
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000.0
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children(): mob.queue_free()
	await process_frame
	world.level = 90
	world._update_hud()
	fresh()
	# The start is in a village, where no skill is admitted.
	for slot: Dictionary in world.field_population.slots:
		if not world._skill_zone_blocked(): break
		var rect: Variant = slot.region.get("source_rect")
		if rect is Rect2i: world.player.global_position = world.field_map.cell_to_world((rect as Rect2i).get_center() - world.field_map.coordinates.origin)
	return not world._skill_zone_blocked()

func fresh() -> void:
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()

func learn(id: String) -> Dictionary:
	var catalog = world.original_skills.catalog
	catalog.learned[id] = 1
	catalog.revision += 1
	fresh()
	var skill: Dictionary = catalog.resolve(catalog.record_for(id))
	# Their original materials (skill_costs_summon_certificate_main_test owns them).
	for item: String in skill.get("items", {}): world.inventory[item] = 100
	return skill

func target(undead: bool, offset: Vector2 = Vector2(48, 0)) -> TwilightMonster:
	var monster: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"Skill probe", "hp":100000, "ac":0, "lv":1, "race":"언데드" if undead else "동물"}, world.player, world, null)
	monster.set_physics_process(false)
	monster.global_position = world.player.global_position + offset
	world.selected_monster = monster
	return monster

func auto_heal() -> void:
	learn(FULL_HEAL)
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.quickslots[0] = {"kind":"skill", "id":FULL_HEAL, "skill_id":FULL_HEAL, "auto":true}
	var mp: int = world.mp
	world._run_auto_heal_quickslots()
	check(world.mp == mp and world.hp == world._effective_max_hp(), "AUTO 풀 힐 is not cast at full HP")
	world.hp = maxi(1, world._effective_max_hp() / 10)
	var low: int = world.hp
	world._run_auto_heal_quickslots()
	check(world.hp > low and world.mp < mp, "AUTO 풀 힐 heals a badly hurt character for its MP: HP %d -> %d, MP %d -> %d" % [low, world.hp, mp, world.mp])
	fresh()
	world.quickslots[0]["auto"] = false
	world.hp = low
	world._run_auto_heal_quickslots()
	check(world.hp == low and world.mp == mp, "with AUTO off it is not cast")
	fresh()

func stealth() -> void:
	learn(INVISIBLE)
	var monster: TwilightMonster = target(false)
	world.mp = world._effective_max_mp()
	var mp: int = world.mp
	check(world._cast_job_skill("인비지블리티", true) and world.is_player_concealed() and world.mp < mp, "인비지블리티 hides the character for its MP")
	world.pending_attack.clear()
	world.skill_global_cooldown = 0.0
	world.auto_attack_timer = 0.0
	world._attack()
	check(not world.is_player_concealed(), "an attack ends it")
	monster.free()
	fresh()

func turn_undead() -> void:
	var skill: Dictionary = learn(TURN_UNDEAD)
	var living: TwilightMonster = target(false)
	var mp: int = world.mp
	check(not living.is_undead() and not world._cast_job_skill(str(skill.name), true) and world.mp == mp and living.hp == living.max_hp, "턴 언데드 on the living is refused and spends no MP")
	living.free()
	fresh()
	var undead: TwilightMonster = target(true)
	mp = world.mp
	if not check(undead.is_undead() and world._cast_job_skill(str(skill.name), true) and world.mp < mp, "on an undead it is cast for its MP"): return
	undead.free()
	var service = world.original_skills
	var died: int = 0
	var resisted: int = 0
	for seed_value: int in 40:
		undead = target(true)
		world.rng.seed = seed_value
		service.resolve_turn_undead(skill, undead)
		if undead.dead: died += 1
		elif undead.hp == undead.max_hp: resisted += 1
		undead.free()
	check(died > 0 and died + resisted == 40, "it kills at once or is resisted, never plain damage: %d died, %d resisted" % [died, resisted])
	fresh()

func dash() -> void:
	var skill: Dictionary = learn(FLASH)
	var monster: TwilightMonster = target(false, Vector2(144, 0))
	var service = world.original_skills
	var start: Vector2 = world.player.global_position
	var mp: int = world.mp
	if not check(world._cast_job_skill(str(skill.name), true) and world.mp < mp, "플래시 is cast for its MP"): return
	check(monster.hp == monster.max_hp and service.spell_move.busy(), "nothing is hit before the arrival")
	for i: int in 300:
		if not service.spell_move.busy(): break
		service.tick(1.0 / 60.0)
		await process_frame
	check(not service.spell_move.busy() and world.player.global_position.distance_to(monster.global_position) < start.distance_to(monster.global_position) * 0.5, "it carries the character to the target: %.0f -> %.0f" % [start.distance_to(monster.global_position), world.player.global_position.distance_to(monster.global_position)])
	monster.free()
