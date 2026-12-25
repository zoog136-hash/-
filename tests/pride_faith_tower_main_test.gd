extends SceneTree
## User report 2026-12-08: "원본은 오만과 신념의 탑인데 지금 오만의 탑 입장 경로가
## 사라졌음. 원본처럼 오만과 신념의 탑 마을로 가고 거기서 입장하게 해."
##
## Original 523 route (definition tables of the pinned archive):
## - 마을: Land 46952 "[오만의 탑 리뉴얼] 오만의 탑 입구", Territories 160312
##   "[오만과 신념의 탑 입구] 전역" (IsVillage), merchants, 창고, 회복의 신녀,
##   아덴 텔레포터 and the 1층 포털 placed there (EarthObjectSpawn).
## - 마을 이동: CompetitionDungeon 182 (월드 던전, CompetitionDungeonView title
##   #794592 "오만과 신념의 탑") -> LandTeleport 13002 (100,000 아데나) ->
##   Territories 160322 "[오만과 신념의 탑 입구] 입장 텔레포트"; Land MinLevel 68.
## - 입장: EarthObjectSpawn 27323, class 4103 "[오만의 탑 입구] 오만의 탑 1층 포털"
##   (sprite 16052, RequestTeleport, Range 5) -> EarthObjectUnit LandTeleportID
##   13023 (200,000 아데나) -> Territories 161193 "1층 포털 도착 좌표" in Land
##   22792 "오만의 탑 1층" (MinLevel 68).
## - 층 이동: 2층 이상은 원본 이동 주문서/부적(사용 지역 "오만과 신념의 탑 입구"
##   + 탑 내부) — the existing 오만의 탑 리스트 (UIOmanTower) keeps owning it.
## - 귀환: 귀환 주문서 (원본 #239) in Land 22792 -> CompetitionDungeonLand 692 ->
##   CompetitionDungeon 182 HomeTerritoriesID 160312 (the village) -> its
##   Territories 160332 "[오만의 탑 입구] 부활 리스타트".
## The original UIMapArea/UIMapShortcut lists carry no entry for Land 46952:
## the village is reached from the 월드 던전 list, as here.
##
## Actual Main with the original 523 pack and real screen input: the 던전
## window's 월드 던전 tab and card -> confirmation -> the village; the virtual
## stick along the walk route, then a tap on the 1층 포털 there -> 1층; the held
## 귀환 주문서 on a quick slot, tapped -> 마을. Each arrival is inside the
## original territory box, charged once, saved, and each map entry is timed
## (PRIDE_FAITH_TOWER_LATENCY). Arrival readiness needs presented frames: run
## the pack route under a display (xvfb-run, gl_compatibility). Without the
## pack: SKIPPED (not a pass) after the source-text contract checks.
const NPC_TOUCH = preload("res://tests/npc_touch_point.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const LOADER = preload("res://scripts/boot/dungeon_loading.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const TOWER: int = 182
const TOWER_NAME: String = "오만과 신념의 탑"
const VILLAGE_LAND: int = 46952
const VILLAGE_ARRIVAL: Array = [32758,32700,32796,32712]
const PORTAL_SPAWN: int = 27323
const PORTAL_CLASS: int = 4103
const FIRST_FLOOR_LAND: int = 22792
const FIRST_FLOOR_ARRIVAL: Array = [32726,32795,32731,32804]
const TOWER_HOME: int = 160312
const RESTART: int = 160332
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var latency: Dictionary = {}
var user_files: Dictionary = {}
var world: Node

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("PRIDE_FAITH_TOWER_FAIL: ", label)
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

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5) if is_instance_valid(control) else Vector2.INF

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
	restore_user("user://")
	print("PRIDE_FAITH_TOWER_LATENCY ", JSON.stringify(latency))
	print("PRIDE_FAITH_TOWER_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence, "skipped": skipped}))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	_contract()
	if SOURCE.not_installed():
		print("PRIDE_FAITH_TOWER SKIPPED: run with --source523-pack=<root>")
		await finish(true)
		return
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
	world.gold = 1000000
	world.mark_ownership_changed()
	check(world._save_game(true) == OK, "store the test character's funds")
	if await _village():
		if await _enter_first_floor():
			await _return_home()
	await finish()

## Source-text contract (runs with and without the pack).
func _contract() -> void:
	var town: String = FileAccess.get_file_as_string("res://scripts/npc/source523_town_npcs.gd")
	check(town.contains("16052"), "the 1층 포털 sprite (16052) is a placed portal")
	check(COMPETITION.FAMILY.get("world") == 274, "the 월드 던전 tab reads DungeonCategory 274 (오만과 신념의 탑's category)")
	var window: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
	check(window.contains("[\"world\",\"월드 던전\"]") and window.contains("Callable(self,\"_competition_pressed\").bind(id)"), "the 던전 window keeps the 월드 던전 tab and its card entry")
	var competition: String = FileAccess.get_file_as_string("res://scripts/dungeons/competition_dungeon523.gd")
	check(competition.contains("const UNLISTED: Array[int] = [393,304]"), "#393 오만과 신념의 탑 and #304 신념의 탑 are left out of the list (user decisions)")
	var inputs: String = FileAccess.get_file_as_string("res://scripts/npc/source523_town_npc_inputs.gd")
	check(inputs.contains("\"RequestTeleport\": \"teleport\""), "RequestTeleport NPCs (the 1층 포털) keep their teleport action")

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

func _button_for(node: Node, method: String, args: Array) -> Control:
	var source: Variant = node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source):
		var callback: Callable = source._activation
		if callback.is_valid() and str(callback.get_method()) == method and callback.get_bound_arguments() == args and source._input_area.is_visible_in_tree():
			return source._input_area
	for child: Node in node.get_children():
		var found: Control = _button_for(child, method, args)
		if found != null: return found
	return null

func _hit(control: Control, label: String) -> bool:
	var point: Vector2 = center(control)
	if not check(root.get_visible_rect().has_point(point), "visible touch target: " + label): return false
	await tap(point)
	return true

func _list_clip(node: Node) -> Control:
	while is_instance_valid(node):
		if node is Control and node.clip_contents: return node
		node = node.get_parent()
	return null

func _touch_visible(button: Control) -> bool:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or not root.get_visible_rect().has_point(center(button)): return false
	var clip: Control = _list_clip(button.get_parent())
	return clip == null or Rect2(Vector2.ZERO, clip.size).has_point(clip.get_global_transform_with_canvas().affine_inverse() * center(button))

func _swipe(start: Vector2, stop: Vector2) -> void:
	touch(start, true)
	await process_frame
	var event := InputEventScreenDrag.new()
	event.index = 0; event.position = stop; event.relative = stop - start
	root.push_input(event, true)
	await process_frame
	touch(stop, false)
	await process_frame

## Waits for the map loading owner; returns the elapsed milliseconds.
func _finish_travel(started: int) -> int:
	await frames(2)
	var deadline: int = Time.get_ticks_msec() + 65000
	while LOADER.busy(world) and Time.get_ticks_msec() < deadline: await process_frame
	var elapsed: int = Time.get_ticks_msec() - started
	check(not LOADER.busy(world), "travel input finished")
	await frames(4)
	return elapsed

func _ground_ready(label: String) -> void:
	var renderer: Node = world.field_renderer
	check(is_instance_valid(renderer) and renderer.is_visible_in_tree() and renderer.arrival_readiness().get("ready", false), label + " ground is ready and visible")

## 마을 이동: 던전 -> 월드 던전 -> 오만과 신념의 탑 -> 확인.
func _village() -> bool:
	var row: Dictionary = COMPETITION.entry(TOWER)
	check(not COMPETITION.entries(COMPETITION.WORLD).any(func(entry: Dictionary) -> bool: return int(entry.id) in [393, 304]), "#393 오만과 신념의 탑 and #304 신념의 탑 are not listed")
	evidence["tower_row"] = {"name": row.get("name"), "block": row.get("local_block"), "levels": row.get("levels"), "arrival": row.get("arrival")}
	if not check(not row.is_empty() and str(row.name) == TOWER_NAME, "original CompetitionDungeon 182 is named 오만과 신념의 탑: " + str(evidence.tower_row)): return false
	check(str(row.local_block).is_empty(), "오만과 신념의 탑 is not blocked locally: " + str(row.local_block))
	check(int(row.arrival.get("land_id", -1)) == VILLAGE_LAND and row.arrival.get("bounds") == VILLAGE_ARRIVAL, "the original arrival is the village's 입장 텔레포트 territory")
	world.hud.open_source_dungeons()
	await frames(10)
	var ui: Variant = world.hud.original_main_ui_controller
	var menu: RefCounted = ui.dungeon_window() if is_instance_valid(ui) else null
	if not check(menu != null and menu.is_open(), "the original 던전 window opens"): return false
	if not await _hit(_button_for(menu._scene, "_set_tab", ["world"]), "월드 던전 tab"): return false
	await frames(6)
	var scroller: RefCounted = menu._special
	# The horizontal list builds only the cards near the view; the window's
	# own rows give the card's place.
	var index: int = menu.rows.find_custom(func(entry: Dictionary) -> bool: return int(entry.get("id", -1)) == TOWER)
	evidence["world_tab"] = {"tab": menu.tab, "ids": menu.rows.map(func(entry: Dictionary) -> int: return int(entry.get("id", -1))), "built": scroller.items.filter(func(item: Variant) -> bool: return is_instance_valid(item)).size()}
	if not check(index >= 0, "the 월드 던전 list carries the 오만과 신념의 탑 card: " + str(evidence.world_tab)): return false
	# User decision 2026-12-08 "오만과 신념의 탑은 하나만 남겨": #393 (server set
	# 274, no ServerLimit rows) is hidden; the other server-limited cards stay.
	var named: Array = menu.rows.filter(func(entry: Dictionary) -> bool: return str(entry.get("name", "")) == TOWER_NAME)
	check(named.size() == 1 and int(named[0].id) == TOWER, "exactly one 오만과 신념의 탑 card (#182) is listed: " + str(named.map(func(entry: Dictionary) -> int: return int(entry.id))))
	# 2026-12-24: a dungeon the table repeats for other server sets shows one card.
	check(evidence.world_tab.ids.has(144), "the server-limited 월드 던전 card #144 stays listed")
	for repeated: int in [284, 408, 423, 442, 541]:
		var title: String = str(COMPETITION.entry(repeated).get("name", ""))
		check(not title.is_empty() and menu.rows.filter(func(entry: Dictionary) -> bool: return str(entry.get("name", "")) == title).size() == 1, "월드 던전 #%d %s keeps exactly one listed card" % [repeated, title])
	var button: Control = null
	var clip: Control = _list_clip(scroller.content)
	for step: int in 12:
		button = _button_for(menu._scene, "_competition_pressed", [TOWER])
		if _touch_visible(button): break
		if clip == null: break
		var delta: float = clampf(-scroller.pitch * index, scroller.minimum, 0.0) - scroller.at
		var shift: float = clampf(delta, -clip.size.x * 0.65, clip.size.x * 0.65)
		var origin := Vector2(clip.size.x * (0.16 if shift > 0 else 0.84), clip.size.y * 0.5)
		var transform: Transform2D = clip.get_global_transform_with_canvas()
		await _swipe(transform * origin, transform * (origin + Vector2(shift, 0.0)))
	if not await _hit(button, "오만과 신념의 탑 card"): return false
	await frames(3)
	var modal: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(modal), "the entry confirmation opens: " + str(world.hud.message_label.text)): return false
	var gold: int = int(world.gold)
	var started: int = Time.get_ticks_msec()
	if not await _hit(modal.confirm_button, "입구 이동"): return false
	latency["village_ms"] = await _finish_travel(started)
	evidence["village"] = [_land(), str(world.hud.message_label.text)]
	if not check(_inside(VILLAGE_LAND, VILLAGE_ARRIVAL), "arrived in the 오만과 신념의 탑 village (입장 텔레포트): " + str(evidence.village)): return false
	check(int(world.gold) == gold - 100000, "the village trip charges the original 100,000 아데나 once")
	check(_saved_land() == VILLAGE_LAND, "the village arrival is saved")
	_ground_ready("village")
	return true

## 입장: 마을의 오만의 탑 1층 포털을 화면에서 누른다 -> 걸어가서 -> 1층.
func _enter_first_floor() -> bool:
	var portal: Dictionary = {}
	var names: Array = []
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		names.append(str(npc.get("name", "")))
		if int(npc.get("source523_earth_object_spawn_id", -1)) == PORTAL_SPAWN: portal = npc
	evidence["village_npcs"] = names
	if not check(not portal.is_empty() and int(portal.source523_earth_object_class_id) == PORTAL_CLASS and TOWN.is_placed_portal(portal), "the village places the original 오만의 탑 1층 포털: " + str(names)): return false
	check(names.any(func(name: String) -> bool: return name.contains("텔레포터")) and names.any(func(name: String) -> bool: return name.contains("창고")), "the village keeps its original 텔레포터 and 창고지기")
	world.player.clear_click_path()
	await frames(10)
	# The portal stands north-east of the arrival strip behind the village
	# walls: walk there with the virtual stick (the same input the HUD
	# joystick gives) along the walk route until the portal is on screen
	# with room around it, as a player does.
	var feet: Vector2 = COORD.array_vector(portal.position)
	var visible: Rect2 = root.get_visible_rect().grow(-200)
	var route: PackedVector2Array = world.find_world_path(world.player.global_position, feet)
	if not check(route.size() > 0, "a walk route leads from the arrival to the 1층 포털"): return false
	var steps: int = 0
	var next: int = 0
	var walk_deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < walk_deadline and next < route.size():
		if visible.has_point(COORD.world_to_screen(root, feet + Vector2(0, -28))) and world.player.global_position.distance_to(feet) < 420.0: break
		if world.player.global_position.distance_to(route[next]) < 10.0:
			next += 1
			continue
		world.player.set_touch_vector(world.player.global_position.direction_to(route[next]))
		await physics_frame
		steps += 1
	world.player.set_touch_vector(Vector2.ZERO)
	evidence["walk_frames"] = steps
	evidence["walk_end_distance"] = world.player.global_position.distance_to(feet)
	await frames(20)
	var bodies: Node = world.find_child("Current523TownNpcs", true, false)
	var body: Variant = bodies.bodies.get(str(portal.id)) if bodies != null else null
	evidence["portal_body"] = {"drawn": is_instance_valid(body) and (body as Node2D).is_visible_in_tree(), "missing": bodies.missing.get(str(portal.id), "") if bodies != null else "no_body_layer"}
	check(evidence.portal_body.drawn, "the 1층 포털 is drawn in the village: " + str(evidence.portal_body))
	# Touch a drawn pixel of the portal body the HUD does not cover
	# (displayed_body_pick, 4b355077): the point 28 px above its feet is
	# not drawn by the portal effect, so that touch only walked there.
	var point: Vector2 = NPC_TOUCH.screen_point(root, world, portal)
	evidence["portal_point"] = str(point)
	if not check(root.get_visible_rect().grow(-20).has_point(point), "the 1층 포털 is on screen from the arrival"): return false
	var gold: int = int(world.gold)
	var started: int = Time.get_ticks_msec()
	await tap(point)
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and not LOADER.busy(world) and int(_land().get("land_id", -1)) == VILLAGE_LAND: await process_frame
	var walked: int = Time.get_ticks_msec() - started
	latency["first_floor_ms"] = await _finish_travel(started)
	latency["first_floor_walk_ms"] = walked
	evidence["first_floor"] = [_land(), str(world.hud.message_label.text)]
	if not check(_inside(FIRST_FLOOR_LAND, FIRST_FLOOR_ARRIVAL), "the 1층 포털 brings the player to 오만의 탑 1층 (1층 포털 도착 좌표): " + str(evidence.first_floor)): return false
	check(int(world.gold) == gold - 200000, "the portal charges the original 200,000 아데나 once")
	check(_saved_land() == FIRST_FLOOR_LAND, "the 1층 arrival is saved")
	_ground_ready("오만의 탑 1층")
	return true

## 귀환: the starting 귀환 주문서 on a quick slot, tapped on screen -> 오만의 탑 입구.
func _return_home() -> void:
	var scroll: String = ""
	for name: Variant in world.inventory.keys():
		if str(name).begins_with("귀환 주문서") and int(world.inventory[name]) > 0: scroll = str(name)
	if not check(not scroll.is_empty(), "the character holds a 귀환 주문서: " + str(world.inventory.keys())): return
	var slot: int = world.quickslots.find_custom(func(entry: Variant) -> bool: return entry is Dictionary and (entry as Dictionary).is_empty())
	if not check(slot >= 0 and is_instance_valid(world.hud.original_quickslot_control(slot)), "an empty visible quick slot for the scroll: " + str(slot)): return
	world.quickslots[slot] = {"kind": "item", "id": scroll}
	world._refresh_regional_return_slots()
	# The portal's arrival keeps the travel cooldown briefly, as in the client.
	var cooldown_deadline: int = Time.get_ticks_msec() + 15000
	while float(world.portal_cooldown) > 0.0 and Time.get_ticks_msec() < cooldown_deadline: await process_frame
	await frames(4)
	var control: Control = world.hud.original_quickslot_control(slot)
	var count: int = int(world.inventory.get(scroll, 0))
	var gold: int = int(world.gold)
	var started: int = Time.get_ticks_msec()
	if not await _hit(control, "귀환 주문서 quick slot"): return
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and not LOADER.busy(world) and int(_land().get("land_id", -1)) == FIRST_FLOOR_LAND: await process_frame
	latency["return_ms"] = await _finish_travel(started)
	evidence["return"] = [_land(), str(world.hud.message_label.text), scroll, count, int(world.inventory.get(scroll, 0))]
	var links: Array = SOURCE.related("CompetitionDungeonLand", "LandID", FIRST_FLOOR_LAND)
	check(links.any(func(link: Dictionary) -> bool: return int(link.CompetitionDungeonID) == TOWER) and int(SOURCE.row("CompetitionDungeon", TOWER).get("HomeTerritoriesID", 0)) == TOWER_HOME, "the original home of the 1층 is the village")
	var box: Dictionary = SOURCE.row("Territories", RESTART)
	check(int(box.get("LandID", -1)) == VILLAGE_LAND and str(box.get("Name", "")).contains("부활 리스타트"), "its original restart box: " + str(box))
	check(_inside(VILLAGE_LAND, [box.get("StartX", 0), box.get("StartY", 0), box.get("EndX", 0), box.get("EndY", 0)]), "귀환 brings the player into the restart box of 오만의 탑 입구: " + str(evidence["return"]))
	check(int(world.gold) == gold, "귀환 costs no adena")
	check(int(world.inventory.get(scroll, 0)) == count - 1, "one 귀환 주문서 is used")
	check(_saved_land() == VILLAGE_LAND, "the return is saved: %d" % _saved_land())
	_ground_ready("오만의 탑 입구")
