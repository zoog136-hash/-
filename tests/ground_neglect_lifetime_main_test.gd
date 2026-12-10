extends SceneTree
## Floor items lie for the original ConstantData LandDropItemCheckNeglectTime
## (row 53822, 1800 s). Before, ground_loot_manager.LIFETIME was 600 s, the
## value of row 53812 LandDropItemCheckPeriod (the sweep interval), so drops
## vanished three times sooner than the original.
## Checks: the constant without the pack; on actual Main with the original
## pack, the rows, lifetime() and a real floor drop's expiry, that the drop
## outlives the old 600 s and is removed after 1800 s.
##   godot --headless --path . --script res://tests/ground_neglect_lifetime_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const GROUND = preload("res://scripts/loot/ground_loot_manager.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GROUND_NEGLECT_LIFETIME_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	check(is_equal_approx(GROUND.LIFETIME, 1800.0), "the fallback lifetime is the original 1800 s")
	var ran: bool = not SOURCE.not_installed()
	if not ran: check(is_equal_approx(GROUND.lifetime(), 1800.0), "without the pack lifetime() is 1800 s")
	if ran: await _runtime()
	print("GROUND_NEGLECT_LIFETIME_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original ConstantData floor lifetime on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _runtime() -> void:
	var neglect: Dictionary = SOURCE.row("ConstantData", 53822)
	var period: Dictionary = SOURCE.row("ConstantData", 53812)
	evidence["rows"] = {"53822":[neglect.get("Name"), neglect.get("Value")], "53812":[period.get("Name"), period.get("Value")]}
	check(neglect.get("Name") == "LandDropItemCheckNeglectTime" and str(neglect.get("Value")) == "1800", "row 53822 is LandDropItemCheckNeglectTime 1800")
	check(period.get("Name") == "LandDropItemCheckPeriod" and str(period.get("Value")) == "600", "row 53812 is LandDropItemCheckPeriod 600")
	check(is_equal_approx(GROUND.lifetime(), 1800.0), "lifetime() reads 1800 s from the original row (%s)" % str(GROUND.lifetime()))
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 30: await process_frame
	if not check(QA.enter_game(w), "actual Main entry"): return
	w.save_timer = -100000
	w.field_population.set_process(false)
	w._clear_monsters()
	w._clear_drops()
	var item: Dictionary = {}
	for record: Variant in (w.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if record is Dictionary and record.get("slot") == "material" and int(record.get("source_item_class_id", -1)) > 0: item = record; break
	if not check(not item.is_empty(), "a registered original material record"): return
	var view: Button = w._spawn_ground_drop(str(item.name), w.player.global_position, 1, "neglect", {"item_record":item})
	if not check(view != null, "a real floor drop is placed"): return
	var id: String = str(view.get_meta("id"))
	var record: Dictionary = w.ground_loot.records.get(id, {})
	var span: float = float(record.get("expires_at", 0.0)) - float(record.get("created_at", 0.0))
	evidence["span"] = span
	check(absf(span - 1800.0) < 0.01, "the floor drop expires 1800 s after it lands (%s)" % str(span))
	# 601 s after landing (past the old 600 s) it is still on the floor.
	var now: float = Time.get_unix_time_from_system()
	record.created_at = now - 601.0
	record.expires_at = record.created_at + span
	w.ground_loot.prune()
	check(w.ground_loot.records.has(id), "after 601 s the drop is still on the floor")
	# After 1800 s it is gone.
	record.created_at = now - 1801.0
	record.expires_at = record.created_at + span
	w.ground_loot.prune()
	check(not w.ground_loot.records.has(id), "after 1801 s the drop is removed")
	w.queue_free()
	await process_frame
