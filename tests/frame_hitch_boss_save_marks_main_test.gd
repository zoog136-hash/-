extends SceneTree
## A slow frame's record names what happened in it: which event asked for the
## save, whether the save ran at once or in the background, the first hit on a
## body, hits on a boss and a boss nearby. Counters only: nothing is written
## for an ordinary frame, and saves and damage are unchanged. Actual Main, no
## pack bytes.
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FRAME_HITCH_MARKS_FAIL: " + label)

func named() -> Dictionary: return HITCH._counters

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main class selection")
	world.set_process(false)
	world.player.set_physics_process(false)
	HITCH.enabled = true
	# Saves asked for by two events are one save that names both.
	world.deferred_save_enabled = true
	named().clear()
	world._request_deferred_save("tick_item_buffs")
	world._request_deferred_save()
	check(named().keys().filter(func(key: String) -> bool: return key.begins_with("save.")).is_empty(), "asking alone records nothing")
	check(world._save_game(true) == OK, "the save itself still succeeds")
	check(named().get("save.why.tick_item_buffs") == 1 and named().get("save.why.other") == 1 and named().get("save.run.sync") == 1, "a save names who asked: %s" % str(named()))
	named().clear()
	world._save_game(true)
	check(named().get("save.why.direct") == 1 and not named().has("save.why.other"), "reasons belong to one save only")
	named().clear()
	world._save_game(true, {"gold":world.gold})
	check(named().get("save.changes.gold") == 1, "a transaction names what it changes: %s" % str(named()))
	named().clear()
	world._save_game(true, {}, {}, true)
	check(not named().has("save.run.sync"), "a check that writes nothing is not a save")
	# Hits.
	var actors: Array = []
	for boss: bool in [false, true]:
		var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
		world.monsters_root.add_child(actor)
		actor.setup({"name":"시험 대상", "hp":1000000, "lv":1, "atk":0, "def":0}, world.player, world, null)
		actor.set_physics_process(false)
		actor.field_boss_presentation = boss
		actors.append(actor)
	named().clear()
	var before: int = actors[0].hp
	for _i: int in 3: world._deal_successful_player_hit(actors[0], 10)
	check(actors[0].hp < before and named().get("hit.first_on_target") == 1 and not named().has("hit.on_boss"), "only the first hit on a body is marked: %s" % str(named()))
	named().clear()
	for _i: int in 2: world._deal_successful_player_hit(actors[1], 10)
	check(named().get("hit.first_on_target") == 1 and named().get("hit.on_boss") == 2, "boss hits are marked")
	# A boss nearby.
	var boss_hud: CanvasLayer = load("res://scripts/monsters/boss_hud.gd").new()
	var owner_stub := Holder.new()
	owner_stub.world = world
	owner_stub.slots = [{"region":{"mode":"boss"}, "monster":actors[1]}]
	actors[1].global_position = world.player.global_position + Vector2(100, 0)
	boss_hud.controller = owner_stub
	root.add_child(boss_hud)
	named().clear()
	boss_hud._process(0.016)
	check(named().get("boss.near") == 1, "a boss within its bar's distance is marked")
	actors[1].global_position = world.player.global_position + Vector2(5000, 0)
	named().clear()
	boss_hud._process(0.016)
	check(not named().has("boss.near"), "a far one is not")
	# The marks reach the record of a slow frame.
	named().clear()
	world._request_deferred_save("roll_drop")
	world._save_game(true)
	HITCH._last_frame = Time.get_ticks_usec() - 900000
	HITCH.frame("marks")
	var found: bool = false
	for entry: Dictionary in HITCH.summary().worst:
		if entry.get("counters", {}).has("save.why.roll_drop"): found = true
	check(found, "the slow frame's record carries the reason")
	print("FRAME_HITCH_MARKS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	boss_hud.queue_free(); owner_stub.free(); world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)

class Holder extends Node:
	var world: Node
	var slots: Array = []
