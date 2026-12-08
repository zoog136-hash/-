extends SceneTree
## Level-ups reuse the original level-up scene (source_main_level_up): it is
## built hidden under the map entry's loading screen and reset in place on
## each level-up, instead of rebuilding Hud_LevelUp in the level-up frame
## (PC: first ~57 ms, every later one ~10 ms). Presentation only: the growth
## of a level-up is unchanged.
## Checks (actual Main): two consecutive level-ups give exactly the values
## the level-up rule gives (level, experience carry, next requirement, max
## HP/MP +45/+9 with HP/MP refilled, attack +2, defense +1, one stat point),
## stats published to the HUD; with the original UI pack, the scene exists
## (hidden, paused) before the first level-up, both level-ups reuse that
## same scene, and after the presentation it is hidden and paused again.
##   godot --headless --path <repo> --script res://tests/level_up_presentation_reuse_main_test.gd [-- --source523-pack=<root>]
const QA = preload("res://tests/qa_class_selection.gd")
const EXP = preload("res://scripts/experience_progression.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LEVEL_UP_PRESENTATION_REUSE_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _expected(world: Node, extra: int) -> Dictionary:
	# The level-up rule of TwilightWorld._check_level_up for one level.
	var next_level: int = int(world.level) + 1
	return {"level": next_level, "experience": extra, "exp_need": EXP.required_for_level(next_level, int(world.exp_need)),
		"max_hp": int(world.max_hp) + 45, "max_mp": int(world.max_mp) + 9, "attack_power": int(world.attack_power) + 2,
		"defense": int(world.defense) + 1, "stat_points": int(world.stat_points) + int(world._stat_points_for_level_up(next_level))}

func _level_up(world: Node, label: String) -> Dictionary:
	var extra: int = 7
	var expected: Dictionary = _expected(world, extra)
	world.experience = int(world.exp_need) + extra
	world.hp = 1
	world.mp = 0
	world._check_level_up()
	var actual: Dictionary = {}
	for key: String in expected: actual[key] = int(world.get(key))
	check(actual == expected, label + ": growth equals the level-up rule " + str({"expected": expected, "actual": actual}))
	check(int(world.hp) == int(world._effective_max_hp()) and int(world.mp) == int(world.max_mp), label + ": HP and MP refilled to the new maximum")
	check(int(world.hud.character_state.get("stat_points", -1)) == int(world.stat_points) if world.hud.get("character_state") is Dictionary else true, label + ": the HUD shows the new stat points")
	return actual

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	for frame: int in 30: await process_frame
	var controller: Variant = world.hud.get("original_main_ui_controller")
	var window: Variant = controller.get("_level_up") if is_instance_valid(controller) else null
	var original_ui: bool = window != null
	evidence["original_ui"] = original_ui
	evidence["prewarm"] = world.last_level_up_prewarm
	var kept: Variant = window.get("_parked") if original_ui else null
	if original_ui:
		check(is_instance_valid(kept) and not kept.visible and kept.process_mode == Node.PROCESS_MODE_DISABLED, "the level-up scene is built hidden and paused before the first level-up")
	_level_up(world, "first level-up")
	if original_ui:
		check(window.last_result.get("reused", false) and is_same(window._scene, kept) and kept.visible, "the first level-up reuses the prepared scene")
	await process_frame
	_level_up(world, "second level-up")
	if original_ui:
		check(window.last_result.get("reused", false) and is_same(window._scene, kept), "the second level-up reuses the same scene")
		await create_timer(5.0).timeout
		await process_frame
		check(not window.is_open() and is_same(window._parked, kept) and not kept.visible and kept.process_mode == Node.PROCESS_MODE_DISABLED, "after the presentation the scene is hidden and paused again")
	print("LEVEL_UP_PRESENTATION_REUSE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
