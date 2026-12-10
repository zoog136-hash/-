extends SceneTree
## Returning while auto hunting (user request 2026-12-08 "자동 사냥 중에도
## 귀환 가능"). The 523 return used to refuse while auto hunting ran
## ("현재 이동 상태에서는 귀환할 수 없습니다"), so the return button, a bag
## return scroll and the quickslot's 귀환 주문서 (각인) · 원본#239 did nothing.
## Now the return runs with auto hunting on and turns it off on arrival in the
## village (as the 523 map teleport does). Other refusals (death, stun, fear,
## hold, charge, travel cooldown) are unchanged.
## With --source523-pack=<root> (actual Main): from a hunting field with auto
## hunting on, (1) the return button and (2) a native 원본#239 return scroll
## each arrive in the start village, (2) spends exactly one scroll, and auto
## hunting is off afterwards. A stunned player is still refused.
##   godot --headless --path <repo> --script res://tests/auto_hunt_return_main_test.gd [-- --source523-pack=<root>]
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DESTINATION = preload("res://scripts/maps/current523_return_destination.gd")
const CROSSROADS := [33267, 32414]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_HUNT_RETURN_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var controller_text: String = FileAccess.get_file_as_string("res://scripts/maps/current523_aden_play_controller.gd")
	var start: int = controller_text.find("func _return_to_aden_impl(")
	var end: int = controller_text.find("\nfunc ", start + 10)
	var body: String = controller_text.substr(start, end - start)
	check(start >= 0 and not body.contains("world.player.auto_enabled or"), "the 523 return does not refuse while auto hunting")
	check(body.contains("world.player.is_stunned()") and body.contains("world.player.is_feared()") and body.contains("world.player.is_held()"), "stun, fear and hold still refuse a return")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	if not world.current523_aden_source_active():
		evidence["runtime"] = "original 523 map not active: returns skipped"
		_finish(world); return
	world.save_timer = -100000
	var village_land: int = int(DESTINATION.start_village().location.LandID)
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	# (1) The return button while auto hunting.
	if not await _to_field(world, waive): _finish(world); return
	world.player.set_auto_enabled(true)
	for frame: int in 20: await process_frame
	check(world.player.auto_enabled, "auto hunting runs in the field")
	var before: Vector2 = world.player.global_position
	world._return_to_spawn()
	await process_frame
	check(_land(world) == village_land and _in_village(world), "the return button arrives in the start village while auto hunting (land %d)" % _land(world))
	check(not world.player.auto_enabled, "auto hunting is off after the return")
	# (2) A native return scroll (원본#239) while auto hunting.
	if not await _to_field(world, waive): _finish(world); return
	var scroll: String = _grant_return_scroll(world)
	if check(not scroll.is_empty(), "a native 원본#239 return scroll is in the bag"):
		world.player.set_auto_enabled(true)
		for frame: int in 20: await process_frame
		var count: int = int(world.inventory.get(scroll, 0))
		# 원본#239 returns to the village its own rule picks for this cell.
		var target: Dictionary = DESTINATION.for_scroll(239, _land(world), _cell(world))
		check(not target.is_empty(), "the scroll has a verified destination village")
		world.consumable_service.try_use(scroll)
		for frame: int in 3: await process_frame
		check(not target.is_empty() and _land(world) == int(target.location.LandID) and _in_village(world, target.village), "the return scroll arrives in its village (%s) while auto hunting" % str(target.get("name", "")))
		check(int(world.inventory.get(scroll, 0)) == count - 1, "exactly one return scroll is spent (%d -> %d)" % [count, int(world.inventory.get(scroll, 0))])
		check(not world.player.auto_enabled, "auto hunting is off after the scroll return")
		evidence["scroll"] = scroll
	# (3) A stunned player is still refused, with auto hunting on.
	if await _to_field(world, waive):
		world.player.set_auto_enabled(true)
		var land: int = _land(world)
		world.player.apply_stun(5.0) if world.player.has_method("apply_stun") else null
		if world.player.is_stunned():
			world._return_to_spawn()
			await process_frame
			check(_land(world) == land and not _in_village(world), "a stunned player is not returned")
			evidence["stun_checked"] = true
	_finish(world)

## The player's 523 source cell is inside the start village territory.
func _in_village(world: Node, village: Rect2i = DESTINATION.start_village().village) -> bool:
	var cell: Vector2i = _cell(world)
	return village.grow(8).has_point(cell)

func _cell(world: Node) -> Vector2i:
	var field: Variant = world.call("_aden_play_controller").get("_source_field")
	if field == null: return Vector2i(-1, -1)
	return field.world_to_cell(world.player.global_position) + field.coordinates.origin

func _land(world: Node) -> int:
	var options: Variant = world.call("_aden_play_controller").get("settings")
	return int(options.get("native_land_id", -1)) if options is Dictionary else -1

func _to_field(world: Node, waive: Array) -> bool:
	world.player.set_auto_enabled(false)
	world.portal_cooldown = 0.0
	var moved: Dictionary = world.content523_enter_land(4, [CROSSROADS[0] - 2, CROSSROADS[1] - 2, CROSSROADS[0] + 2, CROSSROADS[1] + 2], waive)
	for frame: int in 5: await process_frame
	world.portal_cooldown = 0.0
	return check(bool(moved.get("ok", false)) and not _in_village(world), "travel to a hunting field outside the village (%s)" % str(moved.get("reason", "")))

func _grant_return_scroll(world: Node) -> String:
	var before: Dictionary = world.inventory.duplicate()
	# Catalog records carry the original key "m523:item:<ItemClass>" (the bare
	# "239" is no sourceId, so nothing was granted); a blessed copy is the
	# record ":bless:1" key when the plain one is absent.
	for key: String in ["m523:item:239", "m523:item:239:bless:1"]:
		if not world._catalog_item_from_source_id(key).is_empty():
			world._grant_playtest_catalog_variant(key, 3)
			break
	for name: Variant in world.inventory:
		if int(world.inventory[name]) > int(before.get(name, 0)) and str(name).contains("귀환"): return str(name)
	return ""

func _finish(world: Node) -> void:
	print("AUTO_HUNT_RETURN_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "returns to Aden while auto hunting on the original map")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
