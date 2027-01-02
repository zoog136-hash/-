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
	var life_id: int = 7
	func _notification(what: int) -> void: if what == NOTIFICATION_PREDELETE: OS.delay_usec(1000)

class Map extends Node2D:
	var parts: int = 30
	func retire_step() -> bool:
		OS.delay_usec(500)
		parts -= 1
		return parts < 0

## The tile pack the next map goes on reading.
class Tiles extends RefCounted:
	var ended: Array = []
	func release_baked(renderer: Node, waiting: Array[Vector2i]) -> void: ended.append([renderer.get_instance_id(), waiting.size()])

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
	check(actors.all(func(actor: Actor) -> bool: return actor.life_id != 7), "and in a life that no holder of it knows")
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
	# The left map's blocks that still waited for tile pictures wait no more.
	var left_map: Node2D = load("res://scripts/maps/current523_aden_play_renderer.gd").new()
	var tiles := Tiles.new()
	left_map._tile_pack = tiles
	left_map._configured = true
	left_map.retire_step()
	check(tiles.ended == [[left_map.get_instance_id(), 0]], "its claims on the shared tile pictures end first: %s" % str(tiles.ended))
	left_map._tile_pack = null
	left_map.free()
	# A world that goes takes the rest along.
	var last := Actor.new()
	release.take_actor(last)
	release.free()
	check(not is_instance_valid(last), "nothing outlives the world")

func land() -> int: return int(w.orim_current_land().get("land_id", -1))

## Its blocks' viewports, its object pictures and its files: everything of the
## old renderer that the new one does not use too.
func held_by(map: Node) -> Array:
	var out: Array = []
	for block: Dictionary in map._blocks.values():
		if is_instance_valid(block.get("viewport")): out.append(weakref(block.viewport))
	if is_instance_valid(map._static_spr): out.append(weakref(map._static_spr))
	for key: String in ["_raw_sources", "_tile_pack"]:
		if map.get(key) != null and not is_same(map.get(key), w.field_renderer.get(key)): out.append(weakref(map.get(key)))
	return out

## Tile pictures the shared pack keeps for the blocks of this renderer.
func claimed(pack: Object, renderer: int) -> int:
	return pack._askers.values().filter(func(asked: Dictionary) -> bool: return asked.has(renderer)).size() if pack != null and "_askers" in pack else 0

## Debuffs that reset a skill's reuse time when their target dies
## (RemoveBuffAfterActionByOnDie): a kill starts it, a living monster carries one
## into the travel.
const ON_KILL := {"spell_id": 999001, "groups": [], "throttle": 5.0}
var resets: int = 0
func kill_debuffs(old: Array) -> void:
	var status: RefCounted = w.original_skills.status
	for actor: Node in [old[1], old[2]]:
		actor.hp = actor.max_hp
		check(status.set_source_debuff(actor, "left_land_test", 60.0, {"ac": 1}, {"buff_id": 999001, "group": -7, "priority": 1, "on_kill": ON_KILL}), "a debuff on a living monster")
	old[2].take_damage(100000000)
	status.tick(0.01)
	check(int(w.original_skills.event_counts.get("source_kill_reset", 0)) == 1, "its target dies: one reset")
	w.skill_cooldowns.erase("source_kill_reset:999001")
	old.remove_at(2)
	resets = 1

func nothing_died(old: Array) -> void:
	var skills: RefCounted = w.original_skills
	skills.status.tick(0.01)
	check(int(skills.event_counts.get("source_kill_reset", 0)) == resets and not w.skill_cooldowns.has("source_kill_reset:999001"), "a living monster left behind was not killed: %d resets" % int(skills.event_counts.get("source_kill_reset", 0)))
	check(not skills.status.debuffs.has(old[1].get_instance_id()), "and its debuff is forgotten")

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
	var pack: Object = w.field_renderer._tile_pack
	var first: int = w.field_renderer.get_instance_id()
	var claims: int = claimed(pack, first)
	var there: Dictionary = w.content523_enter_land(22792, [32720, 32780, 32820, 32880], waive)
	if not check(there.ok, "the tower: %s" % str(there.reason)): return
	for i: int in 240:
		w.max_hp = 1000000; w.hp = w.max_hp
		await process_frame
	evidence["claims"] = claims
	check(not is_instance_id_valid(first) and claimed(pack, first) == 0, "the first map's claims on the tile pictures ended with it: %d of %d" % [claimed(pack, first), claims])
	var old: Array = w.monsters_root.get_children().filter(func(child: Node) -> bool: return child is TwilightMonster and not child.get_meta("is_player_combatant", false))
	var hunted: Node = old[0] if not old.is_empty() else null
	var map: Node = w.field_renderer
	check(old.size() >= 10, "monsters stand there: %d" % old.size())
	kill_debuffs(old)
	var experience: int = w.experience
	var back: Dictionary = w.content523_enter_land(4, [33439, 32811, 33443, 32815], waive)
	if not check(back.ok and land() == 4, "back to 기란: %s" % str(back.reason)): return
	var held: Array = held_by(map)
	check(held.size() >= 2, "the old map still holds its files and pictures: %d" % held.size())
	check(w.field_renderer != map and is_instance_valid(map) and not map.visible and map.process_mode == Node.PROCESS_MODE_DISABLED, "the old map is hidden and disabled")
	check(old.all(func(actor: Node) -> bool: return is_instance_valid(actor) and actor.dead and not actor.is_inside_tree() and not actor.is_queued_for_deletion()), "its actors are dead, out of the tree and not freed in this frame")
	check(not old.any(func(actor: Node) -> bool: return actor in w.monsters_root.get_children()), "none is in the new Land")
	if hunted != null: hunted.take_damage(100000000)
	check(w.experience == experience, "a blow that lands on one pays nothing")
	nothing_died(old)
	var began: int = Time.get_ticks_msec()
	var frames: int = 0
	var map_msec: int = -1
	var seconds: float = 0.0
	while (alive(old) > 0 or is_instance_valid(map)) and Time.get_ticks_msec() - began < 20000:
		if map_msec < 0 and not is_instance_valid(map): map_msec = Time.get_ticks_msec() - began
		await process_frame
		frames += 1
	if map_msec < 0: map_msec = Time.get_ticks_msec() - began
	evidence["journey"] = {"actors": old.size(), "frames": frames, "msec": Time.get_ticks_msec() - began, "map_msec": map_msec}
	check(held.all(func(part: WeakRef) -> bool: return part.get_ref() == null), "what only the old map held went with it: %s" % str(held.map(func(part: WeakRef) -> String: return str(part.get_ref()))))
	check(int(w.original_skills.event_counts.get("source_kill_reset", 0)) == resets, "and no later tick took one for a kill")
	check(alive(old) == 0 and not is_instance_valid(map), "all of them are freed: %d actors left" % alive(old))
	check(frames >= 3, "over several frames: %d" % frames)
	check(land() == 4 and w.field_renderer.visible and str(w.field_renderer.problem).is_empty(), "the new map goes on")
	w.queue_free()
	for i: int in 3: await process_frame
