extends SceneTree
## A monster the player had poisoned died after the player, the level-up filled
## HP while the death was still open, and the next save could never be loaded:
## the character came back as an empty default one ("사망 저장 HP 불일치").
## Actual Main: death, a poisoned kill with a level-up under the death popup,
## the save the phone writes when the app is paused, a reload with everything
## still owned and still dead, then the revival. A save an older build already
## wrote that way loads too.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var pack_ran: bool = false
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DEATH_LEVELUP_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func run() -> void:
	root.size = Vector2i(2000, 897)
	await start()
	if check(QA.enter_game(world), "character ready"): await death()
	print("DEATH_LEVELUP_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "the revival at the restart village")))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func death() -> void:
	world.gold = 123456
	world.inventory["시험 물건"] = 7
	world.mark_ownership_changed()
	# A saved bag: its item records are locked, and a death that loses no item
	# leaves every one of them the same object.
	for number: int in 6:
		var id: String = str(900001 + number)
		world.inventory["시험 검 %d" % number] = 1
		world.item_instances[id] = {"name":"시험 검 %d" % number, "level":number, "opaque":{"keep":[number]}, "record":{"name":"시험 검 %d" % number, "slot":"weapon", "type":"한손검", "options":{"list":[number, 2]}}}
	world.next_item_instance_id = 900010
	world.mark_ownership_changed()
	check(world._save_game(true) == OK, "the bag is saved")
	var bag: Dictionary = world.item_instances
	var before: String = JSON.stringify(bag, "", true, true)
	var locked: Array = bag.keys().filter(func(id: String) -> bool: return bag[id].get("record", {}).is_read_only())
	check(locked.size() >= 6, "its records are locked: %d" % locked.size())
	world.experience = maxi(0, world.exp_need - 1)
	world.hp = 1
	world._on_player_poison_tick(2)
	await frames()
	if not check(world.hp == 0 and world.death_recovery.blocked(), "the player is dead"): return
	var kept: Array = locked.filter(func(id: String) -> bool: return world.item_instances.has(id) and is_same(world.item_instances[id].record, bag[id].record))
	evidence["records_kept"] = [kept.size(), locked.size()]
	check(kept.size() == locked.size(), "the death copies no unchanged item record: %d of %d kept" % [kept.size(), locked.size()])
	check(JSON.stringify(world.item_instances, "", true, true) == before and not is_same(world.item_instances["900001"].opaque, bag["900001"].opaque), "the bag's content is the same, its own fields are copies")
	var level: int = world.level
	world.experience = world.exp_need - 1
	var monster: Node = null
	for candidate: Node in get_nodes_in_group("monsters"):
		if candidate is TwilightMonster and not candidate.dead: monster = candidate; break
	if monster != null:
		monster.hp = 1
		monster.apply_poison(5.0, 10, 1.0)
		monster._tick_poison(1.1)
		await frames()
	evidence["poisoned_kill"] = monster != null and monster.dead
	if world.level == level:
		world.experience = world.exp_need
		world._check_level_up()
	check(world.level > level, "the poisoned kill levels up")
	check(world.hp == 0 and world.death_recovery.blocked(), "the dead stay dead: HP %d" % world.hp)
	check(world._save_game_durable(true) == OK, "the save of a paused app is written")
	level = world.level
	world.queue_free()
	await frames()
	await start()
	check(world.level == level and world.gold == 123456 and int(world.inventory.get("시험 물건", 0)) == 7 and not world.death_recovery.save_blocked, "the character is loaded: Lv.%d, %d 아데나, %s" % [world.level, world.gold, world.hud.message_label.text])
	check(world.hp == 0 and world.death_recovery.blocked(), "still dead, waiting for the revival")
	check(world._save_game(true) == OK, "and can be saved")
	# What an older build left on disk.
	var older: Dictionary = {"death_recovery523":world.death_recovery.export_state(), "hp":1877}
	check(world.death_recovery.check_load(older).is_empty() and int(older.hp) == 0, "a save with HP beside an open death loads as dead")
	# The restart village needs the original map.
	if not PRESENCE.definitions(): return
	pack_ran = true
	var revived: Dictionary = world.death_recovery.resurrect()
	await frames(10)
	check(world.hp > 0 and not world.death_recovery.blocked() and world.gold == 123456, "the revival works: HP %d %s" % [world.hp, revived.get("message", "")])
	check(world._save_game(true) == OK, "saved alive")
