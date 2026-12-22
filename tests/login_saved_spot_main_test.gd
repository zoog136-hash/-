extends SceneTree
## Entering from the character lobby loads the save in several frames under the
## Loading overlay (#1969). The deferred original-map open ran in the frame
## between the map and the position and put the character on the saved spot; the
## rest of the load then moved him to the host map's old position: every login
## on the 아덴 continent started in 기란 마을. Actual Main with the original pack
## and the real boot condition (paused tree, a "twilight_loading" node): a
## character that paid for a map teleport to 글루딘 마을, and one in 클라우디아,
## come back where they were, twice in a row, with the same 아데나.
## A test that opens Main without the overlay cannot see this.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
var world: Node
var store: RefCounted
var character: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

class Overlay extends Node:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LOGIN_SAVED_SPOT_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions(): await original()
	paused = false
	ACCOUNT.session.clear()
	print("LOGIN_SAVED_SPOT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "logging in on the original map")))
	quit(0 if failures.is_empty() else 1)

func login() -> bool:
	if not check(store.open().get("ok", false) and store.select_character(character).get("ok", false), "character selected"): return false
	var overlay := Overlay.new()
	root.add_child(overlay)
	await process_frame
	paused = true
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var waited: int = 0
	while not bool(world.get("_boot_loading_finished")) and waited < 20000:
		await process_frame
		waited += 1
	overlay.queue_free()
	paused = false
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	world.set_process(false)
	world.player.set_physics_process(false)
	return check(bool(world.get("_boot_overlay_active")) and world.current523_aden_source_active(), "Main boots under the loading overlay and the original map opens")

func place() -> Array:
	return [int(world._aden_play_controller().current_source_land().get("land_id", -1)), world.player.global_position.round()]

## The lobby return: save, close Main, log in again.
func again(label: String) -> bool:
	var left: Array = place()
	var gold: int = world.gold
	if not check(world._save_game(true) == OK, label + ": saved"): return false
	world._finish_background_save(true)
	world.queue_free()
	await frames(6)
	if not await login(): return false
	evidence[label] = [left, place()]
	return check(place()[0] == left[0] and (place()[1] as Vector2).distance_to(left[1]) < 200.0 and world.gold == gold, "%s: back at %s, not %s" % [label, left, place()])

func go(land_id: int, name: String) -> bool:
	for row: Dictionary in TELEPORT.destinations():
		if int(row.land_id) != land_id or not (name.is_empty() or str(row.name).contains(name)): continue
		world.portal_cooldown = 0.0
		var moved: Dictionary = await world._current523_map_teleport_impl(str(row.id), true)
		return check(moved.get("ok", false) and place()[0] == land_id, "%s is reached: %s" % [name, str(moved.get("reason", ""))])
	return check(false, name + " is a destination")

func original() -> void:
	root.size = Vector2i(2000, 897)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated user directory"): return
	var classes: RefCounted = CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "account opens"): return
	var made: Dictionary = store.create_character("접속기사", 1, 1, classes)
	if not check(made.get("ok", false), "character created"): return
	character = str(made.id)
	if not await login(): return
	pack_ran = true
	var start: Array = place()
	evidence["new character"] = start
	check(start[0] == 4, "a new character starts in 기란")
	world.level = 85
	world.exp_need = world.EXP_PROGRESSION.table_requirement(85)
	world.gold = 100000000
	world._update_hud()
	if await go(4, "글루딘") and check((place()[1] as Vector2).distance_to(start[1]) > 5000.0, "글루딘 is far from 기란"):
		if await again("글루딘"): await again("글루딘, once more")
	if await go(7783, ""): await again("클라우디아")
	world.queue_free()
	await frames()
