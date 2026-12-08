extends SceneTree
## The 시련의 탑 coins keep their original "use only on a tower floor, inside
## its rectangles" rule (ConsumeTerritoryClass 10353, 100 rectangles), but
## the rule must cost nothing at use time. The first coin use built the 100
## rectangles from the original rows in its own frame (PC 47.7 ms); later
## uses read the cached rectangles (PC 7-16 us). Entering a tower floor now
## builds them under the loading screen (field_population
## _prewarm_trial_tower_areas), so the first use reads the same cached value.
## Checks (actual Main, original pack): the tower Land rule (45374 + 10n up
## to 46364); the prewarm runs on a tower floor only and leaves the exact
## rectangles the use check reads (same object, no rebuild); and the use
## answer switches exactly with the position: inside -> usable, the
## exclusive end cell -> "좌표 밖", a non-tower field -> "층에서만", back
## inside -> usable.
##   godot --headless --path <repo> --script res://tests/trial_tower_area_switch_main_test.gd [-- --source523-pack=<root>]
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const S = preload("res://scripts/loot/current523_native_stack.gd")
const E = preload("res://scripts/loot/source523_item_effects.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const LAND := 45374
const LOW := Vector2i(32768, 32832)
const OUT := Vector2i(32831, 32894)
const COIN := 137513
class Host extends TwilightWorld:
	var original_regional_owner_fixture: bool = false
	func current523_aden_source_active() -> bool: return original_regional_owner_fixture or super.current523_aden_source_active()
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRIAL_TOWER_AREA_SWITCH_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _timed(world: Node, spec: Dictionary) -> Array:
	var started: int = Time.get_ticks_usec()
	var answer: String = S._trial_tower_problem(world, spec)
	return [answer, Time.get_ticks_usec() - started]

func _run() -> void:
	check(TwilightWorld.trial_tower_land(45374) and TwilightWorld.trial_tower_land(45384) and TwilightWorld.trial_tower_land(46364), "tower floors 45374 + 10n up to 46364")
	check(not TwilightWorld.trial_tower_land(45375) and not TwilightWorld.trial_tower_land(46374) and not TwilightWorld.trial_tower_land(4), "other Lands are not tower floors")
	var world: Node = load("res://Main.tscn").instantiate()
	world.set_script(Host)
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	var item: Dictionary = D.variant_item(D.definition_id(str(COIN)).get("native_record", {}), 1)
	var spec: Dictionary = S.profile(item).get("spec", {}) if not item.is_empty() else {}
	if not spec.has("source_trial_tower_territory_id"):
		evidence["runtime"] = "original 523 coin definition not installed: switch checks skipped"
		_finish(world); return
	var population: Variant = world.field_population
	var previous_field: Variant = population.field
	var previous_map: PlayableField = world.field_map
	var previous_position: Vector2 = world.player.global_position
	# A non-tower field prepares nothing.
	E._areas.clear()
	population._prewarm_trial_tower_areas()
	check(population.last_trial_tower_prewarm.is_empty() and E._areas.is_empty(), "a non-tower field reads no tower rectangles")
	# A tower floor prepares the exact rectangles the use check reads.
	var tower := OriginalPlayableField.new()
	tower.definition = {"source_land_id": LAND}
	tower.data = {"source_land_id": LAND}
	check(tower.coordinates.configure([LOW.x, LOW.y], [64, 64]), "tower floor 1 source coordinates")
	population.field = tower
	var prewarm_started: int = Time.get_ticks_usec()
	population._prewarm_trial_tower_areas()
	evidence["prewarm_usec"] = Time.get_ticks_usec() - prewarm_started
	population.field = previous_field
	var prepared: Variant = E._areas.get(E.SOURCE.verified_key() + ":areas:" + JSON.stringify([10353]))
	check(population.last_trial_tower_prewarm.get("areas") == 100 and prepared is Array and (prepared as Array).size() == 100, "the tower floor prepares its 100 original rectangles: " + str(population.last_trial_tower_prewarm))
	check(is_same(E.consume_areas([10353]), prepared), "the use check reads the prepared rectangles (no rebuild)")
	# The answer follows the position exactly.
	world.field_map = tower
	world.original_regional_owner_fixture = true
	world.player.global_position = tower.coordinates.to_world(Vector2(LOW))
	var inside: Array = _timed(world, spec)
	world.player.global_position = tower.coordinates.to_world(Vector2(OUT))
	var edge: Array = _timed(world, spec)
	world.field_map = previous_map
	world.original_regional_owner_fixture = false
	world.player.global_position = previous_position
	var away: Array = _timed(world, spec)
	world.field_map = tower
	world.original_regional_owner_fixture = true
	world.player.global_position = tower.coordinates.to_world(Vector2(LOW))
	var back: Array = _timed(world, spec)
	world.field_map = previous_map
	world.original_regional_owner_fixture = false
	world.player.global_position = previous_position
	evidence["answers"] = {"inside": inside, "edge": edge, "away": away, "back": back}
	check(str(inside[0]).is_empty(), "inside the first rectangle the coin is usable: " + str(inside[0]))
	check(str(edge[0]).contains("좌표 밖"), "the exclusive end cell refuses: " + str(edge[0]))
	check(str(away[0]).contains("층에서만"), "off the tower floor refuses: " + str(away[0]))
	check(str(back[0]).is_empty(), "back inside the coin is usable again: " + str(back[0]))
	check(is_same(E.consume_areas([10353]), prepared), "the rectangles were never rebuilt across the switches")
	tower.close()
	_finish(world)

func _finish(world: Node) -> void:
	print("TRIAL_TOWER_AREA_SWITCH_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "trial tower coin area switches with the original definition")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
