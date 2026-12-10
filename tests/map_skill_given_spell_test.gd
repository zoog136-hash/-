extends SceneTree
## Map skills (LandAttribute GivenSpellClassID): the SpellClass a 523 Land
## gives is a skill record owned only while the open Land gives it.
## Without --source523-pack the original tables are absent: reported skipped.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_SKILL_GIVEN_SPELL_FAIL: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

func _run() -> void:
	if _pack_root().is_empty():
		print("MAP_SKILL_GIVEN_SPELL_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"checks":0,"failures":[]}))
		quit(0)
		return
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world), "actual Main startup")
	await QA.wait_for_aden_source(self, world)
	check(world.current523_aden_source_active(), "523 field opened")
	var catalog = world.original_skills.catalog
	var given: Dictionary = {}
	for row: Dictionary in SOURCE.rows("LandAttribute"):
		if int(row.get("LandAttributeTypeID", -1)) == 31 and int(row.get("Value", 0)) > 0: given[int(row.Value)] = true
	var records: Array = []
	for record: Dictionary in catalog.records:
		if record.has("map_spell523"): records.append(record)
	evidence["given_spells"] = given.size()
	evidence["records"] = records.size()
	evidence["skipped"] = catalog.source523.map_spell_skipped
	check(not records.is_empty() and records.size() + catalog.source523.map_spell_skipped.size() == given.size(), "every given spell is a map skill record or listed with its reason: %d + %d of %d" % [records.size(), catalog.source523.map_spell_skipped.size(), given.size()])
	if records.is_empty():
		_finish(world); return
	var skill: Dictionary = records[0]
	var spell: int = int(skill.map_spell523)
	check(world.current523_land_rule("GivenSpellClassID").is_empty() and not catalog.owned(skill), "Aden gives no map skill: not owned")
	check(str(world._quickslot_registration_error("skill", str(skill.id))).contains("이 지역에서만"), "outside its Land a map skill cannot be put on a quick slot: " + str(world._quickslot_registration_error("skill", str(skill.id))))
	# Inside a Land that gives it (the controller's per-Land rule cache, as
	# filled from the LandAttribute rows of that Land).
	var controller = world.get("_current523_aden_play_controller")
	var saved_key: String = controller._land_rules_key
	var saved_rules: Dictionary = controller._land_rules
	controller._land_rules = {"GivenSpellClassID":[spell]}
	check(catalog.owned(skill), "inside a Land that gives spell %d the map skill is owned: %s" % [spell, str(skill.name)])
	controller._land_rules = saved_rules; controller._land_rules_key = saved_key
	check(not catalog.owned(skill), "leaving the Land ends the map skill")
	_finish(world)

func _finish(world: Node) -> void:
	print("MAP_SKILL_GIVEN_SPELL_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
