extends SceneTree
## Skill scans walk only the current class's records (user 2026-12-01:
## "스킬은 해당 케릭터 직업만 보게해 다른직업 까지 다보지마"): the catalog's
## class_records() and the combat proc / owned indices hold only records the
## job may use, follow a job change, and the world's passive/quickbar scans use
## the job's skills_db rows. Results stay those of the full scans.
const CATALOG = preload("res://scripts/skills/skill_catalog.gd")
const ORIGIN := "LINEAGEM_20250617"
var checks: int = 0
var failures: Array[String] = []

class FakeWorld extends Node:
	var job_class: String = "기사"

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr(message)

func ids(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return str(r.id))

func run() -> void:
	var catalog = CATALOG.new()
	var world := FakeWorld.new()
	root.add_child(world)
	catalog.world = world
	catalog.records = [
		{"id":"k1","class":"기사","classes":["기사"],"mode":"proc","origin":ORIGIN},
		{"id":"e1","class":"요정","classes":["요정"],"mode":"proc","origin":ORIGIN},
		{"id":"s1","class":"기사","classes":["기사","요정"],"mode":"recovery","origin":ORIGIN},
		{"id":"w1","class":"마법사","classes":["마법사"],"mode":"stats","origin":ORIGIN},
		{"id":"eq_e","class":"요정","classes":["요정"],"mode":"proc","equipment_spell523":77,"origin":ORIGIN},
	]
	catalog.learned = {"k1":1,"e1":1,"s1":1,"w1":1}
	check(ids(catalog.class_records()) == ["k1","s1"], "기사 class records: %s" % [ids(catalog.class_records())])
	check(ids(catalog.combat_proc_records()) == ["k1"], "기사 proc records: %s" % [ids(catalog.combat_proc_records())])
	check(ids(catalog.possible_owned_records()) == ["k1","s1"], "기사 possible owned: %s" % [ids(catalog.possible_owned_records())])
	# Same result as the full scan ending in permitted().
	var full: Array = catalog.records.filter(func(r: Dictionary) -> bool: return catalog.permitted(r))
	check(ids(full) == ids(catalog.class_records()), "class records equal the full permitted scan")
	# A cached list is reused until the job or the catalog changes.
	check(is_same(catalog.class_records(), catalog.class_records()), "class records cached")
	world.job_class = "요정"
	check(ids(catalog.class_records()) == ["e1","s1","eq_e"], "요정 after a job change: %s" % [ids(catalog.class_records())])
	check(ids(catalog.combat_proc_records()) == ["e1","eq_e"], "요정 proc records follow the job: %s" % [ids(catalog.combat_proc_records())])
	check(ids(catalog.possible_owned_records()) == ["e1","s1","eq_e"], "요정 possible owned follow the job: %s" % [ids(catalog.possible_owned_records())])
	catalog.records.append({"id":"e2","class":"요정","classes":["요정"],"mode":"proc","origin":ORIGIN})
	check(ids(catalog.class_records()).has("e2"), "a catalog change rebuilds the class records")
	catalog.revision += 1
	world.job_class = "마법사"
	check(ids(catalog.class_records()) == ["w1"], "마법사 class records: %s" % [ids(catalog.class_records())])

	# World rows: original rows by classes, other rows by class or 공용.
	var source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(source.contains("for value: Variant in _current_job_skill_rows():"), "world scans use the job's rows")
	var at: int = source.find("func _current_job_skill_rows() -> Array:")
	check(at > 0, "world job rows helper present")
	var host := GDScript.new()
	host.source_code = "extends RefCounted\nconst ORIGINAL_SKILL_ORIGINS: Array = [\"LINEAGEM_20250617\",\"LINEAGEM_CURRENT_LOCAL_20261029\",\"OFFICIAL_REFERENCE_20261029\"]\nvar skills_db: Array = []\nvar job_class: String = \"기사\"\nvar _job_skill_rows: Array = []\nvar _job_skill_rows_key: Array = []\n" + source.substr(at, source.find("\nfunc ", at + 10) - at) + "\n"
	check(host.reload() == OK, "world job rows helper compiles alone")
	var w: RefCounted = host.new()
	w.skills_db = [
		{"id":"k1","class":"기사","classes":["기사"],"origin":ORIGIN},
		{"id":"e1","class":"요정","classes":["요정"],"origin":ORIGIN},
		{"id":"s1","class":"요정","classes":["요정","기사"],"origin":ORIGIN},
		{"id":"legacy_common","class":"공용"},
		{"id":"legacy_elf","class":"요정"},
		"not a row",
	]
	check(ids(w._current_job_skill_rows()) == ["k1","s1","legacy_common"], "기사 world rows: %s" % [ids(w._current_job_skill_rows())])
	w.job_class = "요정"
	check(ids(w._current_job_skill_rows()) == ["e1","s1","legacy_common","legacy_elf"], "요정 world rows follow the job: %s" % [ids(w._current_job_skill_rows())])
	w.skills_db = w.skills_db.duplicate()
	w.skills_db.append({"id":"e3","class":"요정","classes":["요정"],"origin":ORIGIN})
	check(ids(w._current_job_skill_rows()).has("e3"), "replaced skills_db rebuilds the rows")

	world.queue_free()
	print("SKILLS_OWN_CLASS_SCAN_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
