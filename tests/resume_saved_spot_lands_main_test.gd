extends SceneTree
## Closing the game inside a Land that declares an in-Land rule (NoTeleport,
## NoSpell, NoDropItem, TakeDeathPenaltyFromNPC, …) reopened the character in
## Giran: a paid 특수 던전, all of 클라우디아, 말하는 섬 던전 2층, 그림자 신전
## 3/4층 … (28 of the 138 places the game itself lets a player enter). The
## saved spot now reopens with every rule the ways in already pass.
## Actual Main with the original pack: a selected account character enters
## 클라우디아 마을 (Land 7783, map teleport) and 버림받은 자들의 땅 (Land 22701,
## the 특수 던전 entry), saves, Main is freed and opened again: same Land, same
## place, balances unchanged. Every map destination that can be entered can be
## resumed, except where the original forbids logging in (BlockLoginEnter,
## 이계의 균열 47111), which still opens in Giran. A level the Land refuses is
## still refused. Without the pack: skipped.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
const PLAY = preload("res://scripts/maps/current523_aden_play_controller.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const LOGIN_RULE := "BlockLoginEnter"
const DUNGEON_LAND: int = 22701
var world: Node
var store: RefCounted
var character: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RESUME_SAVED_SPOT_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	check(not PLAY.RESUME_WAIVE.has(LOGIN_RULE), "the original login rule is never waived")
	if PRESENCE.definitions(): await original()
	ACCOUNT.session.clear()
	print("RESUME_SAVED_SPOT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "saved spots reopened on actual Main")))
	quit(0 if failures.is_empty() else 1)

func enter() -> bool:
	if not check(store.open().get("ok", false) and store.select_character(character).get("ok", false), "character selected"): return false
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	await frames()
	return check(world.current523_aden_source_active(), "the original map opens")

func leave() -> void:
	world._finish_background_save(true)
	world.queue_free()
	await frames(6)

func land() -> int: return int(world._aden_play_controller().current_source_land().get("land_id", -1))

## Saves here, closes Main and opens it again with the same character.
func reopen(label: String, stays: bool) -> bool:
	var before: int = land()
	var at: Vector2 = world.player.global_position
	var gold: int = world.gold
	if not check(world._save_game(true) == OK, label + ": saved"): return false
	await leave()
	if not await enter(): return false
	evidence[label] = [before, land()]
	check(world.gold == gold, label + ": 아데나 unchanged")
	if stays: return check(land() == before and world.player.global_position.distance_to(at) < 200.0, "%s: reopens in Land %d where it was saved, not Land %d" % [label, before, land()])
	return check(land() == 4, "%s: opens in Giran, not Land %d" % [label, land()])

func original() -> void:
	root.size = Vector2i(2000, 897)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated user directory"): return
	var classes: RefCounted = CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "account opens"): return
	var made: Dictionary = store.create_character("복원기사", 1, 1, classes)
	if not check(made.get("ok", false), "character created"): return
	character = str(made.id)
	if not await enter(): return
	pack_ran = true
	world.level = 85
	world.exp_need = world.EXP_PROGRESSION.table_requirement(85)
	world.gold = 100000000
	world.inventory["다이아"] = 100000 # 이계의 균열 is paid in 다이아
	world._update_hud()
	places()
	var town: String = destination(7783)
	if check(not town.is_empty(), "a 클라우디아 destination") and check((await world._current523_map_teleport_impl(town, true)).get("ok", false) and land() == 7783, "the map teleport enters 클라우디아"):
		if not await reopen("클라우디아", true): return
	if check(world.dungeon_play.has_method("enter_special_loading") or world.has_method("dungeon523_enter_land_loading"), "the 특수 던전 entry exists"):
		var row: Dictionary = DEF.row("Land", DUNGEON_LAND)
		var moved: Dictionary = await world.dungeon523_enter_land_loading(DUNGEON_LAND, dungeon_bounds(), {"gold":world.gold})
		if check(moved.get("ok", false) and land() == DUNGEON_LAND, "the 특수 던전 %s is entered: %s" % [str(row.get("Name", "")), str(moved.get("reason", ""))]):
			if not await reopen("특수 던전", true): return
	var rift: String = destination(47111)
	if not check(not rift.is_empty(), "이계의 균열 is a destination"): return
	var entered: Dictionary = await world._current523_map_teleport_impl(rift, true)
	if check(entered.get("ok", false) and land() == 47111, "the map teleport enters 이계의 균열: %s" % str(entered.get("reason", ""))):
		await reopen("이계의 균열 (BlockLoginEnter)", false)
	await leave()

func destination(land_id: int) -> String:
	for row: Dictionary in TELEPORT.destinations(): if int(row.land_id) == land_id: return str(row.id)
	return ""

## The arrival box of the 특수 던전's own LandTeleport.
func dungeon_bounds() -> Array:
	for link: Dictionary in DEF.rows("LandTeleportTerritories"):
		var territory: Dictionary = DEF.row("Territories", int(link.get("TerritoryID", 0)))
		if int(territory.get("LandID", -1)) == DUNGEON_LAND: return [int(territory.StartX), int(territory.StartY), int(territory.EndX), int(territory.EndY)]
	return []

func names(context: Dictionary) -> Array:
	return context.get("source_travel_holds", []).map(func(hold: Variant) -> String: return str(hold.get("type", {}).get("Name", hold.get("reason", ""))) if hold is Dictionary else str(hold))

## The level the Land itself asks for (its MinLevel attribute), not its teleport.
func own_minimum(land_id: int) -> int:
	for rule: Dictionary in DEF.related("LandAttribute", "LandID", land_id):
		if str(DEF.row("LandAttributeType", int(rule.LandAttributeTypeID)).get("Name", "")) == "MinLevel": return int(rule.Value)
	return 0

## Every map destination: what lets the player in also lets the save reopen.
func places() -> void:
	var controller: RefCounted = world._aden_play_controller()
	var active: Dictionary = controller._active_entry_context
	var state: Dictionary = controller._actor_state(world)
	var entered: int = 0
	var lost: Array[String] = []
	var login: Array[int] = []
	for row: Dictionary in TELEPORT.destinations():
		var id: int = int(row.land_id)
		var asset: String = str(DEF.row("Land", id).get("AssetPath", ""))
		var cell := Vector2i(Rect2i(row.bounds[0], row.bounds[1], row.bounds[2] - row.bounds[0] + 1, row.bounds[3] - row.bounds[1] + 1).get_center())
		controller._active_entry_context = {}
		if not str(controller._entry_context(id, asset, cell, state, "", world.MAP523_ARRIVAL_WAIVE).get("source_travel_hold", "")).is_empty(): continue
		entered += 1
		controller.resume_saved_spot(id)
		var back: Dictionary = controller._entry_context(id, asset, cell, state)
		controller.resume_saved_spot(-1)
		if str(back.get("source_travel_hold", "")).is_empty(): continue
		if names(back) == [LOGIN_RULE]: login.append(id)
		else: lost.append("%s %s" % [str(row.name), names(back)])
	controller._active_entry_context = active
	evidence["places"] = {"entered":entered, "lost":lost.size(), "login_rule":login}
	check(entered > 100 and lost.is_empty(), "%d places can be entered, all reopen: lost %s" % [entered, lost])
	check(login == [47111], "only the original login rule still holds: %s" % [login])
	# A rule that judges the character is not one of them.
	controller._active_entry_context = {}
	var low: Dictionary = state.duplicate()
	low["level"] = 1
	var guarded: Dictionary = {}
	for row: Dictionary in TELEPORT.destinations(): if own_minimum(int(row.land_id)) >= 60: guarded = row; break
	if check(not guarded.is_empty(), "a destination whose own Land has a minimum level"):
		controller.resume_saved_spot(int(guarded.land_id))
		var refused: Dictionary = controller._entry_context(int(guarded.land_id), str(DEF.row("Land", int(guarded.land_id)).get("AssetPath", "")), Vector2i(guarded.bounds[0], guarded.bounds[1]), low)
		controller.resume_saved_spot(-1)
		evidence["min_level"] = [guarded.name, names(refused)]
		check(names(refused) == ["MinLevel"], "a Land's minimum level still refuses the saved spot: %s" % [names(refused)])
	controller._active_entry_context = active
