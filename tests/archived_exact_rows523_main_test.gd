extends SceneTree
## Reviewed archived exact SpellClass rows (2026-11-30): TWILIGHT approximate
## skills whose exact original row exists in 523 without a learn row.
##   godot --headless --path <repo> --script res://tests/archived_exact_rows523_main_test.gd
## Data: every reviewed local skill exists in the catalog and names one row.
## Without the original archive (CI) nothing changes: the TWILIGHT cooldown
## stays and no original effect row is returned. With the archive installed
## (--source523-pack locally) the row's canonical SHA-256 matches, the cooldown
## stays (decision B, 2026-12-10: no SpellLearnLimit, blocked by the 12-08
## original-only rule) and the effect owner selects that row, while the
## public skill binding file stays untouched.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ARCHIVED := preload("res://scripts/skills/archived_rows523.gd")
const BINDINGS_SHA := "497a594e7312ce98dd966b737b1bfb4555072af3c0d5b63d61b8ee2c33075346"
## Original CastDelay (ms) of the reviewed rows, for the installed check.
const CAST_DELAY := {"lmref_050018bd28f1dfd0":4000, "lmref_964e41aa9b3083bc":7000, "lmref_2ca9a34d309b2587":3000,
	"lmref_ad190c228820dd8a":10000, "lmref_5660d019a1364de0":5000, "lmref_6c44f6838ea44995":5000, "lm_f4de23ba3ed83d50":1000}
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("ARCHIVED_EXACT_ROWS523_FAIL ", note)
	return ok

func run() -> void:
	var skills: Dictionary = ARCHIVED.skills()
	check(skills.size() == CAST_DELAY.size(), "seven reviewed rows " + str(skills.keys()))
	check(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json").sha256_text() == BINDINGS_SHA, "the public skill binding file is unchanged")
	var bound: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")).skills
	for id: String in skills:
		check(not bound.has(id) and str(skills[id].row_sha256).length() == 64 and int(skills[id].spell_id) > 0, "reviewed row is outside the public binding " + id)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "총사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	var catalog = world.original_skills.catalog
	var installed: bool = not ARCHIVED.SOURCE_ROWS.not_installed()
	metrics["installed"] = installed
	for id: String in CAST_DELAY:
		var record: Dictionary = catalog.record_for(id)
		if not check(not record.is_empty(), "catalog has " + id): continue
		var row: Dictionary = world.original_skills._current_source_effect_row(record)
		metrics[str(record.name)] = {"cooldown":record.get("cooldown"),"row":int(row.get("ID",-1))}
		if installed:
			# Decision (B) 2026-12-10, with the 12-08 original-only rule (9a65940a):
			# the exact row exists but has no SpellLearnLimit row, so the original
			# 523 cannot learn it. The skill stays blocked and its values unchanged:
			# no CastDelay projection (archived_rows523.apply refuses a blocked row).
			var spell_id: int = int(skills[id].spell_id)
			check(not ARCHIVED.row_for(id).is_empty() and ARCHIVED.SOURCE_ROWS.related("SpellLearnLimit", "SpellClassID", spell_id).is_empty(),
				"%s exact archived row has no original SpellLearnLimit" % str(record.name))
			check(bool(record.get("runtime_blocked", false)) and not catalog.original_spell_bound(record),
				"%s stays blocked by the original-only rule: %s" % [str(record.name), str(record.get("blocked_reason"))])
			check(not record.has("source523_archived") and not record.has("source523_cast_delay_ms") \
				and not is_equal_approx(float(record.get("cooldown", 0)), float(CAST_DELAY[id]) / 1000.0),
				"%s keeps its value without the archived CastDelay %s" % [str(record.name), str(record.get("cooldown"))])
			check(int(row.get("ID",-1)) == spell_id, "%s effect owner selects the reviewed row" % str(record.name))
		else:
			check(row.is_empty() and not record.has("source523_archived"), "%s unchanged without the original archive" % str(record.name))
	world.queue_free()
	for i: int in 2: await process_frame
	ARCHIVED.reset()
	print("ARCHIVED_EXACT_ROWS523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, bool(metrics.get("installed", false)), "archived CastDelay and effect rows against the installed archive")))
	quit(0 if failures.is_empty() else 1)
