extends SceneTree
## Original 523 skill damage (user decision 2026-12-08): master attack/status
## skills whose bound SpellClass declares SpellDamageBase / SpellDamageDice*
## deal that base + dice (player_skills523._apply_original_damage_dice).
## tests/fixtures/original_skill_damage_targets523.json pins the 18 rows read
## from the original source.zip (SpellClass → SpellBonus, spell level 0).
## With the original pack every row must resolve to exactly those values;
## without it only the fixture, the bindings and the roll are checked and the
## output says so (it is not a pass for the original values).
const SOURCE = preload("res://scripts/skills/player_skills523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_SKILL_DAMAGE523_FAIL: ", label)
	return ok

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/original_skill_damage_targets523.json"))
	check(fixture is Dictionary and fixture.get("schema") == "twilight.original-only.skill-damage-targets.v1", "the pinned original damage rows load")
	var rows: Array = fixture.get("skills", []) if fixture is Dictionary else []
	check(rows.size() == 18, "18 original damage rows are pinned (%d)" % rows.size())
	var bindings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")).get("skills", {})
	var rng := RandomNumberGenerator.new(); rng.seed = 523
	for row: Dictionary in rows:
		var id: String = str(row.skill_id)
		check(int(bindings.get(id, {}).get("spell_id", -1)) == int(row.spell_id), "%s is bound to original SpellClass %d" % [str(row.name), int(row.spell_id)])
		check(int(row.number) >= 0 and int(row.number) <= 1000 and int(row.sides) >= 0, "%s dice are well formed" % str(row.name))
		if str(row.mode) == "turn_undead": continue
		var record: Dictionary = {"power":int(row.base), "source_damage_dice":{"number":int(row.number), "sides":int(row.sides)}}
		var low: int = int(row.base) + int(row.number)
		var high: int = int(row.base) + int(row.number) * int(row.sides)
		for roll: int in 40:
			var value: int = SOURCE.roll_power(record, rng)
			if value < low or value > high: check(false, "%s roll %d outside %d~%d" % [str(row.name), value, low, high]); break
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	for i: int in 4: await process_frame
	var catalog = world.original_skills.catalog
	var native: bool = not catalog.source523.profiles.is_empty()
	evidence["original_pack"] = native
	if native:
		for row: Dictionary in rows:
			var record: Dictionary = catalog.record_for(str(row.skill_id))
			if not check(not record.is_empty(), "%s record exists" % str(row.name)): continue
			var job: String = str(record.get("classes", [record.get("class", "")])[0])
			if job == "공용": job = "마법사"
			world.job_class = job
			catalog.revision += 1
			var resolved: Dictionary = catalog.resolve(record)
			if str(row.mode) == "turn_undead":
				check(not resolved.has("source_damage_dice"), "턴 언데드 keeps its own kill rule")
				continue
			var dice: Dictionary = resolved.get("source_damage_dice", {})
			check(int(resolved.get("power", -1)) == int(row.base) and int(dice.get("number", -1)) == int(row.number) and int(dice.get("sides", -1)) == int(row.sides),
				"%s resolves to the original %d+%dd%d (got power %s, dice %s, job %s, block %s, relic %s, approx_child %s, source523 %s)" % [str(row.name), int(row.base), int(row.number), int(row.sides), str(resolved.get("power")), str(dice),
				job, str(resolved.get("source523_block_reason", "")), str(resolved.get("relic_resolved_id", "")), str(resolved.has("approx_child")), JSON.stringify(resolved.get("source523", {}))])
	else:
		evidence["scope"] = "523 pack not installed: fixture, bindings and roll checked; per-skill original values need the pack"
		print("VALIDATION_SCOPE ", evidence.scope)
	world.queue_free()
	for i: int in 2: await process_frame
	print("ORIGINAL_SKILL_DAMAGE523_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)
