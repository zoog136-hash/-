extends SceneTree
## A character that dies while the original pack is absent (no map at all) can
## be revived: before, it stayed at 0 HP with "현재 지역 시작 지점을 확인할 수
## 없습니다". Actual Main without the pack: death, the death window's own revive
## button, a failed save that changes nothing, the save and its reload.
const QA = preload("res://tests/qa_class_selection.gd")
var world: Node
var mapped: bool = false # the full pack check runs this too
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("REVIVE_WITHOUT_PACK_FAIL: ", label)
	return ok

func frames(count: int = 6) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames()
	world.save_timer = -100000

func run() -> void:
	root.size = Vector2i(2000, 897)
	OS.set_environment("TWILIGHT_COOKED_ACTORS", "0")
	await start()
	if check(QA.enter_game(world), "character ready"): await cases()
	print("REVIVE_WITHOUT_PACK_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func die() -> bool:
	world.hp = 1
	world._on_player_poison_tick(2)
	await frames()
	return check(world.hp == 0 and world.death_recovery.blocked(), "the player is dead")

func cases() -> void:
	mapped = world.field_map != null
	if not mapped: check(world.astar == null and not world._is_walkable_world(world._spawn_position()), "there is no map to stand on")
	world.gold = 4321
	if not await die(): return
	var here: Vector2 = world.player.global_position
	world.quest_service.save_blocked = true
	var refused: Dictionary = world.death_recovery.resurrect()
	check(not refused.ok and world.hp == 0 and world.death_recovery.blocked() and world.player.global_position == here, "a save that fails changes nothing: " + str(refused.message))
	world.quest_service.save_blocked = false
	var result: Dictionary = world.death_recovery.resurrect()
	check(result.ok and world.hp > 0 and not world.death_recovery.blocked(), "revived: %s, HP %d" % [result.message, world.hp])
	check(world.player.global_position.is_finite() and world.gold == 4321, "at a place, nothing lost")
	check(not world.death_recovery.resurrect().ok, "once")
	# Dead when the game was closed: the next start offers it again.
	if not await die(): return
	check(world._save_game(true) == OK, "a dead character is saved")
	world.queue_free()
	await frames()
	await start()
	if not check(world.hp == 0 and world.death_recovery.blocked(), "still dead after a restart"): return
	# The button a player presses; with the pack the original popup is there.
	if not mapped:
		var overlay: Control = world.death_recovery.death_overlay
		if check(is_instance_valid(overlay), "the death window is open"):
			for button: Button in overlay.find_children("*", "Button", true, false): button.pressed.emit()
	else: check(world.death_recovery.resurrect().ok, "revived at the village")
	await frames()
	check(world.hp > 0 and not is_instance_valid(world.death_recovery.death_overlay), "alive again: %d, %s" % [world.hp, world.hud.message_label.text])
	check(world._save_game(true) == OK, "saved alive")
	world._load_game(true)
	await frames()
	check(world.hp > 0 and not world.death_recovery.blocked() and world.gold == 4321, "alive after a reload")
