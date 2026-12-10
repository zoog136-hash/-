extends SceneTree
## Original Pierce{Melee,Range,Magic}DamageReduction (enchant extras
## source_*_flat_reduction_ignore) is damage-reduction ignore, never damage
## (user rule 2026-12-10 "everything as in the original"). On actual Main with
## a fixture monster: a target with flat reduction R loses max(R - ignore, 0)
## of the hit, never more than the base hit when R < ignore, and a negative
## reduction (a received-damage bonus) is not ignored. The original runes are
## checked in pack mode by accessory_enchant_stats_test.
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DAMAGE_REDUCTION_IGNORE_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check(COMBAT.reduction_after_ignore(8, 3) == 5, "reduction 8 with ignore 3 leaves 5")
	check(COMBAT.reduction_after_ignore(8, 10) == 0, "ignore above the reduction leaves 0, never negative")
	check(COMBAT.reduction_after_ignore(-3, 5) == -3, "a negative reduction (received-damage bonus) is not ignored")
	check(COMBAT.reduction_after_ignore(8, -2) == 8, "a negative ignore changes nothing")
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	world.player.set_physics_process(false)
	var target: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"리덕션 무시 검증", "hp":999999, "lv":1, "ac":0, "crit":0}, world.player, world, null)
	target.set_physics_process(false)
	var status = world.original_skills.status
	for reduction: int in [8, 2, -3]:
		status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":60.0, "values":{"reduction":reduction}}
		for ignore: int in [0, 3, 10]:
			var hit: int = status.damage_after_reduction(100, target, 0.0, ignore)
			var expected: int = 100 - (maxi(reduction - ignore, 0) if reduction > 0 else reduction)
			check(hit == expected, "reduction %d, ignore %d: the hit is %d (got %d)" % [reduction, ignore, expected, hit])
			if reduction > 0: check(hit <= 100, "reduction %d, ignore %d: never more than the base hit" % [reduction, ignore])
	# Without the pack no worn item has an original ignore: the common hit
	# boundary applies the full reduction and carries nothing to the target.
	status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":60.0, "values":{"reduction":8}}
	for kind: String in ["melee", "ranged", "magic"]:
		check(COMBAT.typed_flat_ignore(world, kind) == 0, "no worn original ignore without the pack (%s)" % kind)
		check(world.original_skills.target_damage(100, target, kind) == 92, "%s hit loses the full reduction 8 without an ignore" % kind)
		check(not target.has_meta("incoming_reduction_ignore"), "%s hit carries no ignore when none is worn" % kind)
	# The leftover ignore reaches the target's own reduction once, this frame.
	COMBAT.carry_ignore(target, 4)
	check(COMBAT.take_ignore(target) == 4, "the carried ignore is taken by the next reduction step")
	check(COMBAT.take_ignore(target) == 0, "the carried ignore is taken once")
	COMBAT.carry_ignore(target, 4)
	var carried_frame: int = Engine.get_process_frames()
	while Engine.get_process_frames() == carried_frame: await process_frame
	check(COMBAT.take_ignore(target) == 0, "a carried ignore never reaches a later frame's hit")
	world.queue_free()
	await process_frame
	print("DAMAGE_REDUCTION_IGNORE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
