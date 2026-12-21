extends SceneTree
## User decision 2026-12-21 (원본대로, 원본 값만): the 오만과 신념의 탑 village
## lacked its 신념의 탑 1층 포털, because the 523 pack 63fb1355 has no
## EarthObjectSpawn row for EarthObjectClass 5091. One row is supplied at the
## class's own Territories 200341 in the format of the 오만 counterpart
## EarthObjectSpawn 27323 (source523_town_npc_inputs.SUPPLEMENT_SPAWNS,
## "원본 스폰 행 누락 보충(사용자 결정)"), only while the pack lacks it.
##
## Original values checked against the installed tables:
## - EarthObjectClass 5091 "[오만과 신념의 탑 입구] 신념의 탑 1층 포털", SpriteID 19099
## - EarthObjectUnit 6231: UnitID 32 (LandTeleportID) -> LandTeleport 14051
##   (TeleportCost 300,000, CurrencyID 1 아데나) -> LandTeleportTerritories 4901
##   -> Territories 199524 "[신념의 탑] 입구" (Land 47914)
## - EarthObjectDialogActions 5191: EarthActionTypeID 19 RequestTeleport
## - EarthObjectAttribute 5471: type 15 (Range) 5
## - Territories 200341 "[오만과 신념의 탑 입구] 신념의 탑 입구포탈": Land 46952, 32805,32729
## - missing adena: ErrorMessage 13991 (ProtocolID 1005 ErrorCode 2) ->
##   UIErrorTextData_Korean 4511 "아데나가 부족합니다"
## A tapped RequestTeleport portal moves at once (user request 2026-11-19: NPC
## taps open their function without the talk window), as the 오만 portal does.
##
## Actual Main with the original 523 pack: the village (Land 46952, the
## original 입장 텔레포트 box) is entered through the controller's map entry;
## the virtual stick walks to each portal and a real touch on its drawn body
## uses it. 299,999 아데나 -> the original refusal, nothing charged, still in
## the village; 1,000,000 -> 300,000 charged once, inside Territories 199524,
## saved. Regression: the 오만 1층 포털 (27323, class 4103 @ 161173) still
## charges 200,000 and arrives inside Territories 161193 (Land 22792).
## Without the pack: SKIPPED (not a pass) after the source-text contract.
const NPC_TOUCH = preload("res://tests/npc_touch_point.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INPUTS = preload("res://scripts/npc/source523_town_npc_inputs.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const LOADER = preload("res://scripts/boot/dungeon_loading.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const AREA_PLAY = preload("res://scripts/maps/current523_aden_play_controller.gd")
const VILLAGE_LAND: int = 46952
const VILLAGE_ARRIVAL: Array = [32758,32700,32796,32712]
const BELIEF_CLASS: int = 5091
const BELIEF_TERRITORY: int = 200341
const BELIEF_CELL: Array = [32805,32729]
const BELIEF_SPRITE: int = 19099
const BELIEF_LAND: int = 47914
const BELIEF_ARRIVAL: Array = [32719,32859,32727,32868]
const BELIEF_COST: int = 300000
const PRIDE_SPAWN: int = 27323
const PRIDE_CLASS: int = 4103
const PRIDE_CELL: Array = [32801,32676]
const PRIDE_LAND: int = 22792
const PRIDE_ARRIVAL: Array = [32726,32795,32731,32804]
const PRIDE_COST: int = 200000
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var world: Node

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("BELIEF_TOWER_PORTAL_FAIL: ", label)
	return condition

func _initialize() -> void: _run.call_deferred()

func frames(count: int = 6) -> void:
	for frame: int in count: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(6)

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func finish(skipped: bool = false) -> void:
	if is_instance_valid(world): world.queue_free()
	await frames(2)
	if not skipped: restore_user("user://")
	print("BELIEF_TOWER_PORTAL_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence, "skipped": skipped}))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	_contract()
	if SOURCE.not_installed():
		print("BELIEF_TOWER_PORTAL SKIPPED: run with --source523-pack=<root>")
		await finish(true)
		return
	_tables()
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if not check(QA.enter_game(world, "기사"), "actual Main entry"):
		await finish(); return
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	if not check(world.current523_aden_source_active(), "the original 523 map is active on Main: " + str(world.loading_readiness())):
		await finish(); return
	world.level = 90
	if await _to_village("belief"):
		var belief: Dictionary = _village_portal(BELIEF_CLASS)
		evidence["belief_portal"] = {"id": belief.get("id"), "cell": belief.get("source_position"), "sprite": belief.get("source523_sprite_id"), "spawn": belief.get("source523_earth_object_spawn_id")}
		var placed: bool = check(not belief.is_empty() and TOWN.is_placed_portal(belief), "the village places the 신념의 탑 1층 포털: " + str(evidence.belief_portal))
		if placed:
			check(Array(belief.source_position).map(func(v: Variant) -> int: return int(v)) == BELIEF_CELL, "at the original Territories 200341 cell 32805,32729: " + str(belief.source_position))
			check(int(belief.source523_sprite_id) == BELIEF_SPRITE, "with the original SpriteID 19099")
			check(int(belief.source523_direction_id) == 6 and Array(belief.source523_actions).size() == 1 and str(belief.source523_actions[0]) == "teleport", "facing DirectionID 6 with the RequestTeleport action")
			if await _walk_to(belief, "belief"):
				await _refused(belief)
				await _use(belief, BELIEF_LAND, BELIEF_ARRIVAL, BELIEF_COST, "belief")
	if await _to_village("pride"):
		var pride: Dictionary = _village_portal(PRIDE_CLASS)
		if check(not pride.is_empty() and int(pride.source523_earth_object_spawn_id) == PRIDE_SPAWN and Array(pride.source_position).map(func(v: Variant) -> int: return int(v)) == PRIDE_CELL, "the 오만 1층 포털 (27323 @ 161173) is still placed: " + str(pride.get("source_position"))):
			if await _walk_to(pride, "pride"):
				await _use(pride, PRIDE_LAND, PRIDE_ARRIVAL, PRIDE_COST, "pride")
	await finish()

## Source-text contract (runs with and without the pack).
func _contract() -> void:
	var inputs: String = FileAccess.get_file_as_string("res://scripts/npc/source523_town_npc_inputs.gd")
	check(inputs.contains("원본 스폰 행 누락 보충(사용자 결정") and inputs.contains("27323") and inputs.contains("5091"), "the supplement keeps its basis comment and row ids")
	check(INPUTS.SUPPLEMENT_SPAWNS.size() == 1, "exactly one supplementary spawn row")
	var row: Dictionary = INPUTS.SUPPLEMENT_SPAWNS[0]
	check(row == {"ID": 30401, "Name": "", "EarthObjectClassID": BELIEF_CLASS, "DirectionID": 6, "UIMapAreaID": 0, "TerritoriesID": BELIEF_TERRITORY,
		"WarTaxOn": false, "SiegeTaxOn": false, "SpawnManually": false, "ServerLimitSetID": 0, "LinkUIMapAreaID": 0}, "the supplement mirrors EarthObjectSpawn 27323's fields: " + str(row))
	check(TOWN.PORTAL_SPRITES.has(BELIEF_SPRITE), "sprite 19099 is a placed portal visual")

## The original rows behind every value, read from the installed tables.
func _tables() -> void:
	var object_class: Dictionary = SOURCE.row("EarthObjectClass", BELIEF_CLASS)
	check(int(object_class.get("SpriteID", -1)) == BELIEF_SPRITE, "EarthObjectClass 5091 SpriteID 19099: " + str(object_class))
	var units: Array[Dictionary] = SOURCE.related("EarthObjectUnit", "EarthObjectClassID", BELIEF_CLASS)
	check(units.size() == 1 and int(units[0].ID) == 6231 and int(units[0].UnitID) == 32 and int(units[0].Value) == 14051, "EarthObjectUnit 6231 -> LandTeleport 14051: " + str(units))
	var teleport: Dictionary = SOURCE.row("LandTeleport", 14051)
	check(int(teleport.get("TeleportCost", -1)) == BELIEF_COST and int(teleport.get("CurrencyID", -1)) == 1, "LandTeleport 14051 costs 300,000 아데나: " + str(teleport))
	var arrival: Array[Dictionary] = SOURCE.related("LandTeleportTerritories", "LandTeleportID", 14051)
	check(arrival.size() == 1 and int(arrival[0].TerritoryID) == 199524, "LandTeleport 14051 arrives at Territories 199524: " + str(arrival))
	var box: Dictionary = SOURCE.row("Territories", 199524)
	check(int(box.get("LandID", -1)) == BELIEF_LAND and [int(box.StartX), int(box.StartY), int(box.EndX), int(box.EndY)] == BELIEF_ARRIVAL, "Territories 199524 [신념의 탑] 입구 box: " + str(box))
	var actions: Array[Dictionary] = SOURCE.related("EarthObjectDialogActions", "EarthObjectClassID", BELIEF_CLASS)
	check(actions.size() == 1 and int(actions[0].ID) == 5191 and int(actions[0].EarthActionTypeID) == 19, "EarthObjectDialogActions 5191 RequestTeleport: " + str(actions))
	check(str(SOURCE.row("DialogActionType", 19).get("Name", "")) == "RequestTeleport", "DialogActionType 19 is RequestTeleport")
	var range_rows: Array[Dictionary] = SOURCE.related("EarthObjectAttribute", "EarthObjectClassID", BELIEF_CLASS)
	check(range_rows.size() == 1 and int(range_rows[0].ID) == 5471 and int(range_rows[0].EarthObjectAttributeTypeID) == 15 and int(range_rows[0].Value) == 5, "EarthObjectAttribute 5471 Range 5: " + str(range_rows))
	var territory: Dictionary = SOURCE.row("Territories", BELIEF_TERRITORY)
	check(int(territory.get("LandID", -1)) == VILLAGE_LAND and int(territory.StartX) == 32805 and int(territory.StartY) == 32729, "Territories 200341 is the village cell 32805,32729: " + str(territory))
	var twin: Dictionary = SOURCE.row("EarthObjectSpawn", PRIDE_SPAWN)
	check(int(twin.get("EarthObjectClassID", -1)) == PRIDE_CLASS and int(twin.get("TerritoriesID", -1)) == 161173 and str(twin.get("Name", "x")) == "" and int(twin.get("DirectionID", -1)) == 6 and int(twin.get("ServerLimitSetID", -1)) == 0,
		"EarthObjectSpawn 27323 is the format the supplement mirrors: " + str(twin))
	var error: Dictionary = SOURCE.row("ErrorMessage", 13991)
	check(int(error.get("ProtocolID", -1)) == 1005 and int(error.get("ErrorCode", -1)) == 2 and int(error.get("UIErrorTextID", -1)) == TOWN.ADENA_SHORTAGE_TEXT_ID, "ErrorMessage 13991 -> UIErrorTextData 4511: " + str(error))
	# No duplicate: the pack row, when present, wins over the supplement.
	var in_pack: bool = SOURCE.related("EarthObjectSpawn", "EarthObjectClassID", BELIEF_CLASS).any(func(row: Dictionary) -> bool: return int(row.TerritoriesID) == BELIEF_TERRITORY)
	evidence["pack_has_belief_spawn"] = in_pack
	check(INPUTS.supplement_spawns().size() == (0 if in_pack else 1), "the supplement applies only while the pack lacks the row")
	var village: Array = INPUTS.project_regions(VILLAGE_LAND).get(VILLAGE_LAND, [])
	var belief: Array = village.filter(func(row: Dictionary) -> bool: return int(row.get("source523_earth_object_class_id", -1)) == BELIEF_CLASS)
	check(belief.size() == 1, "exactly one 신념의 탑 1층 포털 record in the village projection: " + str(belief.size()))

func _land() -> Dictionary:
	return world.orim_current_land()

func _inside(land_id: int, box: Array) -> bool:
	var at: Dictionary = _land()
	if int(at.get("land_id", -1)) != land_id: return false
	var cell: Array = at.get("cell", [])
	return cell.size() == 2 and int(cell[0]) >= int(box[0]) and int(cell[1]) >= int(box[1]) and int(cell[0]) <= int(box[2]) and int(cell[1]) <= int(box[3])

func _saved_land() -> int:
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if not saved is Dictionary or not saved.get("character_source_cursor") is Dictionary: return -1
	return int(saved.character_source_cursor.get("native_land_id", -1))

func _finish_travel(started: int) -> int:
	await frames(2)
	var deadline: int = Time.get_ticks_msec() + 65000
	while LOADER.busy(world) and Time.get_ticks_msec() < deadline: await process_frame
	check(not LOADER.busy(world), "travel finished")
	await frames(4)
	return Time.get_ticks_msec() - started

func _wait_cooldown() -> void:
	var deadline: int = Time.get_ticks_msec() + 15000
	while float(world.portal_cooldown) > 0.0 and Time.get_ticks_msec() < deadline: await process_frame
	await frames(4)

## Setup: the village's original 입장 텔레포트 box (CompetitionDungeon 182
## arrival, pride_faith_tower_main_test covers that route itself).
func _to_village(label: String) -> bool:
	await _wait_cooldown()
	var controller: RefCounted = world._aden_play_controller()
	var waive: Array = world.MAP523_ARRIVAL_WAIVE + AREA_PLAY.WALK_IN_WAIVE
	var started: int = Time.get_ticks_msec()
	var moved: bool = await controller.enter_source_land_loading(VILLAGE_LAND, VILLAGE_ARRIVAL, waive, {"gold": int(world.gold)})
	world.current523_aden_play_active = bool(controller.get("active"))
	await _finish_travel(started)
	await frames(20)
	return check(moved and _inside(VILLAGE_LAND, VILLAGE_ARRIVAL), "%s: entered the 오만과 신념의 탑 village: %s %s" % [label, str(_land()), str(controller.get("problem"))])

func _village_portal(class_id: int) -> Dictionary:
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if int(npc.get("source523_earth_object_class_id", -1)) == class_id: return npc
	return {}

## The virtual stick along the walk route until the portal is on screen.
func _walk_to(portal: Dictionary, label: String) -> bool:
	world.player.clear_click_path()
	await frames(6)
	var feet: Vector2 = COORD.array_vector(portal.position)
	var visible: Rect2 = root.get_visible_rect().grow(-200)
	var route: PackedVector2Array = world.find_world_path(world.player.global_position, feet)
	# A portal's feet may lie on a blocked tile: the same in-range spots the
	# game's own tap walk (_visit_placed_town_npc) tries.
	var toward: Vector2 = feet.direction_to(world.player.global_position) * TOWN.INTERACT_DISTANCE * 0.75
	for scale: float in [1.0, 0.5]:
		for angle: float in [0.0, -PI / 4.0, PI / 4.0]:
			if not route.is_empty(): break
			var spot: Vector2 = feet + toward.rotated(angle) * scale
			if TOWN.portal_in_range(world.field_map, portal, spot): route = world.find_world_path(world.player.global_position, spot)
	evidence[label + "_route"] = route.size()
	if not check(route.size() > 0, label + ": a walk route leads to the portal"): return false
	var next: int = 0
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and next < route.size():
		if visible.has_point(COORD.world_to_screen(root, feet + Vector2(0, -28))) and world.player.global_position.distance_to(feet) < 420.0: break
		if world.player.global_position.distance_to(route[next]) < 10.0:
			next += 1
			continue
		world.player.set_touch_vector(world.player.global_position.direction_to(route[next]))
		await physics_frame
	world.player.set_touch_vector(Vector2.ZERO)
	await frames(20)
	var bodies: Node = world.find_child("Current523TownNpcs", true, false)
	var body: Variant = bodies.bodies.get(str(portal.id)) if bodies != null else null
	var drawn: bool = is_instance_valid(body) and (body as Node2D).is_visible_in_tree()
	evidence[label + "_body"] = {"drawn": drawn, "missing": bodies.missing.get(str(portal.id), "") if bodies != null else "no_body_layer"}
	check(drawn, label + ": the portal is drawn in the village: " + str(evidence[label + "_body"]))
	return check(root.get_visible_rect().grow(-20).has_point(NPC_TOUCH.screen_point(root, world, portal)), label + ": the portal is on screen")

## 299,999 아데나: the original refusal; nothing charged; still in the village.
func _refused(portal: Dictionary) -> void:
	world.gold = BELIEF_COST - 1
	world.mark_ownership_changed()
	var expected: String = str(SOURCE.row("UIErrorTextData_Korean", TOWN.ADENA_SHORTAGE_TEXT_ID).get("Description", "")).strip_edges()
	check(expected == "아데나가 부족합니다", "UIErrorTextData_Korean 4511 reads 아데나가 부족합니다: " + expected)
	await tap(NPC_TOUCH.screen_point(root, world, portal))
	var deadline: int = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and str(world.hud.message_label.text).strip_edges() != expected: await process_frame
	await frames(6)
	evidence["refusal"] = [str(world.hud.message_label.text), int(world.gold), _land()]
	check(str(world.hud.message_label.text).strip_edges() == expected, "missing adena shows the original sentence: " + str(evidence.refusal))
	check(int(world.gold) == BELIEF_COST - 1 and int(_land().get("land_id", -1)) == VILLAGE_LAND and not LOADER.busy(world), "the refusal charges nothing and stays in the village")

func _use(portal: Dictionary, land_id: int, box: Array, cost: int, label: String) -> void:
	world.gold = 1000000
	world.mark_ownership_changed()
	check(world._save_game(true) == OK, label + ": store the test character's funds")
	await _wait_cooldown()
	var gold: int = int(world.gold)
	var started: int = Time.get_ticks_msec()
	await tap(NPC_TOUCH.screen_point(root, world, portal))
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and not LOADER.busy(world) and int(_land().get("land_id", -1)) == VILLAGE_LAND: await process_frame
	evidence[label + "_ms"] = await _finish_travel(started)
	evidence[label + "_arrival"] = [_land(), str(world.hud.message_label.text)]
	if not check(_inside(land_id, box), "%s: the portal arrives inside the original box: %s" % [label, str(evidence[label + "_arrival"])]): return
	check(int(world.gold) == gold - cost, "%s: the original %d 아데나 is charged once: %d" % [label, cost, int(world.gold)])
	check(_saved_land() == land_id, label + ": the arrival is saved")
