extends SceneTree
## Buff items have no forbidden areas (user decision 2026-12-08 "버프 사용
## 금지구역을 없애"). The acceleration potions (용기의 물약 ...) and the
## 카운터 매직 scroll carried the original ConsumeTerritoryClass 10301
## ("사용 불가 지역") and were refused there ("원본 조건: 이 지역에서는 사용할
## 수 없습니다"); every buff use also paid the area check (item.buff_territory).
## Now no buff path reads those rows: the projection keeps no
## forbidden_territory_class_ids, Main loading prepares no buff area, and the
## use runs no area check. The original data stays in the pack (teleport
## scrolls still read their own "cannot use" areas), and the 시련의 탑 items
## keep their original "only inside the tower" rule.
## With --source523-pack=<root> (actual Main): standing at the center of an
## original 10301 rectangle (where the old check refused: proven with the
## same original rows), a real bag use of 용기의 물약 (원본#19423) applies its
## buff and spends one potion.
##   godot --headless --path <repo> --script res://tests/buff_forbidden_area_removed_main_test.gd [-- --source523-pack=<root>]
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const COURAGE := 19423
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BUFF_FORBIDDEN_AREA_REMOVED_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)

func _run() -> void:
	# No buff path keeps a forbidden-area read or check.
	for path: String in ["res://scripts/loot/current523_native_stack.gd", "res://scripts/loot/patch523_item_use.gd",
			"res://scripts/world.gd", "res://scripts/loot/native_manual_scrolls523.gd", "res://scripts/boot/loading_screen.gd"]:
		var text: String = _source(path)
		check(not text.contains("_buff_territory_problem") and not text.contains("forbidden_territory_class_ids") \
			and not text.contains("forbidden_areas(") and not text.contains("item.buff_territory"), "no buff forbidden-area check in " + path.get_file())
	var projection: String = _source("res://scripts/loot/current523_native_item_projection.gd")
	check(not projection.contains("spec[\"forbidden_territory_class_ids\"]"), "the buff projection keeps no forbidden areas")
	check(not _source("res://scripts/loot/source523_item_effects.gd").contains("prepare_acceleration_areas"), "Main loading prepares no buff use area")
	check(_source("res://scripts/loot/current523_native_stack.gd").contains("static func _trial_tower_problem("), "the 시련의 탑 required-area rule stays")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	if not world.current523_aden_source_active():
		evidence["runtime"] = "original 523 map not active: use skipped"
		_finish(world); return
	world.save_timer = -100000
	# The original rows still exist (data is kept, only not read by buffs).
	var areas: Variant = EFFECTS.forbidden_areas({"territory_class_ids": [10301]})
	if not check(areas is Array and not (areas as Array).is_empty(), "the original 10301 cannot-use rows are still in the pack"):
		_finish(world); return
	var area: Dictionary = areas[0]
	var rect: Rect2i = area.rect
	var item_name: String = _grant(world, "m523:item:%d" % COURAGE, 3)
	if not check(not item_name.is_empty(), "a native 용기의 물약 원본#%d is granted" % COURAGE):
		_finish(world); return
	var record: Dictionary = world._find_catalog_item_record(item_name)
	var uid: String = ""
	for id: Variant in world.item_instances:
		var entry: Variant = world.item_instances[id]
		if entry is Dictionary and str(entry.get("inventory_key", entry.get("name", ""))) == item_name: uid = str(id)
	var profiled: Dictionary = STACK.profile(STACK.proof(world, uid).get("record", record)) if not uid.is_empty() else {}
	evidence["spec"] = {"stage": profiled.get("spec", {}).get("acceleration_stage"), "keys": profiled.get("spec", {}).keys().size()}
	if not profiled.is_empty():
		check(int(profiled.spec.get("acceleration_stage", 0)) == 2 and not profiled.spec.has("forbidden_territory_class_ids"), "the potion keeps its acceleration stage and has no use area")
	# Stand at the center of the original rectangle on its Land.
	var base_map: PlayableField = world.field_map
	var base_position: Vector2 = world.player.global_position
	var field := OriginalPlayableField.new()
	field.definition = {"source_land_id": int(area.land)}
	field.data = {"source_land_id": int(area.land)}
	field.coordinates.configure([rect.position.x, rect.position.y], [maxi(rect.size.x, 1), maxi(rect.size.y, 1)])
	var cell: Vector2i = rect.position + rect.size / 2
	world.field_map = field
	world.player.global_position = field.coordinates.to_world(Vector2(cell) + Vector2(0.5, 0.5))
	var inside: bool = EFFECTS._forbidden(world, areas, world.player.global_position)
	evidence["area"] = {"land": int(area.land), "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "inside": inside}
	check(inside, "the player stands where the original 10301 rows forbade use")
	world.active_item_buffs = {}
	world.item_use_cooldowns = {}
	var count: int = int(world.inventory.get(item_name, 0))
	world._on_inventory_item_activated(item_name)
	await process_frame
	var message: String = str(world.hud.message_label.text)
	world.field_map = base_map
	world.player.global_position = base_position
	var applied: bool = false
	for effect: Variant in world.active_item_buffs.values():
		if effect is Dictionary and int(effect.get("source_item_class_id", 0)) == COURAGE: applied = true
	evidence["use"] = {"message": message, "before": count, "after": int(world.inventory.get(item_name, 0)), "applied": applied}
	check(not message.contains("이 지역에서는"), "no forbidden-area refusal: " + message)
	check(applied and int(world.inventory.get(item_name, 0)) == count - 1, "the buff applies and one potion is spent inside the former forbidden area")
	_finish(world)

func _grant(world: Node, source_id: String, amount: int) -> String:
	var before: Dictionary = world.inventory.duplicate()
	world._grant_playtest_catalog_variant(source_id, amount)
	for name: Variant in world.inventory:
		if int(world.inventory[name]) > int(before.get(name, 0)): return str(name)
	return ""

func _finish(world: Node) -> void:
	print("BUFF_FORBIDDEN_AREA_REMOVED_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "buff use on the original map")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
