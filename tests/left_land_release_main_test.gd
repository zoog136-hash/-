extends SceneTree
## A travel freed the old Land's actors and its map renderer at the end of the
## arrival's frame (phone 523.2622: 395 ms of a 930 ms frame in no named span).
## They go over the next frames now (left_land_release.gd). Plain nodes first;
## then, with the original pack, a real journey: the arrival's frame frees none of
## them, nothing can use them, and a second later all are gone.
const MARK := "LEFT_LAND_RELEASE_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PATH := "res://scripts/maps/left_land_release.gd"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node

class Actor extends Node2D:
	var dead: bool = false
	func _notification(what: int) -> void: if what == NOTIFICATION_PREDELETE: OS.delay_usec(1000)

class Map extends Node2D:
	var parts: int = 30
	func retire_step() -> bool:
		OS.delay_usec(500)
		parts -= 1
		return parts < 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LEFT_LAND_RELEASE_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func alive(nodes: Array) -> int: return nodes.filter(func(node: Variant) -> bool: return is_instance_valid(node)).size()

func run() -> void:
	if check(FileAccess.file_exists(PATH), "the release exists"): await plain()
	if PRESENCE.definitions(): await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("journey"), "a journey on actual Main")))
	quit(0 if failures.is_empty() else 1)

func plain() -> void:
	var release: Node = load(PATH).new()
	root.add_child(release)
	var map := Map.new()
	root.add_child(map)
	var actors: Array = []
	for i: int in 60:
		var actor := Actor.new()
		root.add_child(actor)
		actors.append(actor)
		release.take_actor(actor)
	release.take_map(map)
	check(alive(actors) == 60 and actors.all(func(actor: Actor) -> bool: return actor.dead and not actor.is_inside_tree()), "an actor left behind is dead and out of the tree")
	paused = true # as under the loading cover
	var began: int = Time.get_ticks_msec()
	var most: int = 0
	var frames: int = 0
	var left: int = 60
	var map_first: bool = true
	while (alive(actors) > 0 or is_instance_valid(map)) and Time.get_ticks_msec() - began < 5000:
		await process_frame
		frames += 1
		var now: int = alive(actors)
		if now < 60 and is_instance_valid(map): map_first = false
		most = maxi(most, left - now)
		left = now
	paused = false
	var spent: int = Time.get_ticks_msec() - began
	evidence["plain"] = {"frames": frames, "most": most, "msec": spent}
	check(alive(actors) == 0 and not is_instance_valid(map) and release.waiting() == 0, "all are freed: %d left" % alive(actors))
	check(map_first, "the map goes first")
	check(most <= 15 and frames >= 8, "spread over the frames: at most %d of 60 in one, %d frames" % [most, frames])
	check(spent < 2500, "within about a second: %d ms" % spent)
	check(not release.is_processing(), "then it rests")
	# A world that goes takes the rest along.
	var last := Actor.new()
	release.take_actor(last)
	release.free()
	check(not is_instance_valid(last), "nothing outlives the world")

func land() -> int: return int(w.orim_current_land().get("land_id", -1))

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -1e9
	if not check(QA.enter_game(w, "기사"), "actual Main"): return
	await QA.wait_for_aden_source(self, w)
	if not w.current523_aden_source_active():
		print("LEFT_LAND_RELEASE: original map not active")
		return
	w.player.set_physics_process(false)
	w.level = 90
	# 오만의 탑 1층, where many monsters stand near the arrival.
	var waive: Array = w.MAP523_ARRIVAL_WAIVE + w.DUNGEON523_ENTRY_WAIVE
	var there: Dictionary = w.content523_enter_land(22792, [32720, 32780, 32820, 32880], waive)
	if not check(there.ok, "the tower: %s" % str(there.reason)): return
	for i: int in 240:
		w.max_hp = 1000000; w.hp = w.max_hp
		await process_frame
	var old: Array = w.monsters_root.get_children().filter(func(child: Node) -> bool: return child is TwilightMonster and not child.get_meta("is_player_combatant", false))
	var hunted: Node = old[0] if not old.is_empty() else null
	var map: Node = w.field_renderer
	check(old.size() >= 10, "monsters stand there: %d" % old.size())
	var experience: int = w.experience
	var back: Dictionary = w.content523_enter_land(4, [33439, 32811, 33443, 32815], waive)
	if not check(back.ok and land() == 4, "back to 기란: %s" % str(back.reason)): return
	check(w.field_renderer != map and is_instance_valid(map) and not map.visible and map.process_mode == Node.PROCESS_MODE_DISABLED, "the old map is hidden and disabled")
	check(old.all(func(actor: Node) -> bool: return is_instance_valid(actor) and actor.dead and not actor.is_inside_tree() and not actor.is_queued_for_deletion()), "its actors are dead, out of the tree and not freed in this frame")
	check(not old.any(func(actor: Node) -> bool: return actor in w.monsters_root.get_children()), "none is in the new Land")
	if hunted != null: hunted.take_damage(100000000)
	check(w.experience == experience, "a blow that lands on one pays nothing")
	var began: int = Time.get_ticks_msec()
	var frames: int = 0
	while (alive(old) > 0 or is_instance_valid(map)) and Time.get_ticks_msec() - began < 20000:
		await process_frame
		frames += 1
	evidence["journey"] = {"actors": old.size(), "frames": frames, "msec": Time.get_ticks_msec() - began}
	check(alive(old) == 0 and not is_instance_valid(map), "all of them are freed: %d actors left" % alive(old))
	check(frames >= 3, "over several frames: %d" % frames)
	check(land() == 4 and w.field_renderer.visible and str(w.field_renderer.problem).is_empty(), "the new map goes on")
	w.queue_free()
	for i: int in 3: await process_frame
