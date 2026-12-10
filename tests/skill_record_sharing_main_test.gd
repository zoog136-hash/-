extends SceneTree
## World entry keeps one set of skill records (performance, 2026-12-10): the
## world's skills_db and the HUD's job_skills are shallow lists over the skill
## catalog's own record Dictionaries instead of two more deep copies. That is
## only correct while nothing writes into a shared record after configure():
## runtime paths resolve() into copies. This test fails when any exercised
## path writes into a shared record (its bytes change).
##   godot --headless --path . --script res://tests/skill_record_sharing_main_test.gd -- --source523-pack=<root>
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_RECORD_SHARING_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("SKILL_RECORD_SHARING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "shared skill records on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Bytes of every shared record, in catalog order (a write anywhere inside a
## record, nested values included, changes them).
static func _digest(records: Array) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for record: Variant in records: context.update(var_to_bytes(record))
	return context.finish().hex_encode()

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	for i: int in 10: await process_frame
	var service: Variant = w.get("original_skills")
	if not check(service != null, "original skill service is configured"): return
	var records: Array = service.catalog.records
	var world_rows: Array = w.get("skills_db")
	var hud_rows: Array = w.hud.get("job_skills")
	check(not records.is_empty(), "the skill catalog has records")
	# One set of records: the same Dictionaries, in separate lists (a test or
	# adapter may still append to or remove from the world's own list).
	check(not is_same(world_rows, records) and not is_same(hud_rows, records), "world and HUD keep their own lists")
	check(world_rows.size() == records.size() and hud_rows.size() == records.size(), "lists hold every catalog record")
	var shared: bool = true
	for index: int in mini(records.size(), mini(world_rows.size(), hud_rows.size())):
		if not is_same(world_rows[index], records[index]) or not is_same(hud_rows[index], records[index]):
			shared = false
			break
	check(shared, "world and HUD rows are the catalog's own records, not copies")
	var before: String = _digest(records)
	evidence["records"] = records.size()
	# The digest sees a nested write (checked on a copy, never the catalog).
	var probe: Array = records.duplicate(true)
	probe[0]["_sharing_probe"] = {"nested": [1]}
	var probed: String = _digest(probe)
	probe[0]["_sharing_probe"]["nested"].append(2)
	check(probed != before and _digest(probe) != probed, "the record digest detects top-level and nested writes")
	# Paths that read the shared records at runtime.
	var resolved: int = 0
	for record: Dictionary in records:
		if not service.catalog.resolve(record).is_empty(): resolved += 1
		w.call("_skill_record", str(record.get("name", "")))
	evidence["resolved"] = resolved
	w.call("_job_skills")
	w.call("_current_job_skill_rows")
	w.call("_quickbar_job_skills")
	w.call("_rebuild_skill_record_index")
	w.hud.call("open_skills")
	var cast: int = 0
	for record: Dictionary in service.catalog.class_records():
		if cast >= 6 or bool(record.get("runtime_blocked", false)): continue
		w.call("_cast_job_skill", str(record.get("name", "")), false)
		cast += 1
		for i: int in 3: await process_frame
	evidence["casts"] = cast
	w.hud.call("_open_quickslot_picker", "skill", str(records[0].get("name", "")), str(records[0].get("name", "")))
	service.import_state(service.export_state())
	var job: String = str(w.get("job_class"))
	for other: String in ["기사", "요정", "마법사"]:
		if other != job: w.call("_on_job_class_selected", other); break
	w.call("_on_job_class_selected", job)
	for i: int in 30: await process_frame
	check(_digest(records) == before, "no runtime path wrote into a shared skill record")
	check(is_same(w.get("skills_db")[0], records[0]), "the world still reads the catalog's records")
	w.queue_free()
	await process_frame
