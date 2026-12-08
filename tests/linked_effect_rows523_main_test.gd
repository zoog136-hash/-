extends SceneTree
## Linked original effect rows (2026-11-30): 523 skills whose own SpellClass
## row has no effect sprite field ("#메인", "#OFF", "#SpellCastAll" rows such as
## 데몰리션, 트리플 애로우, 스태틱 필드, 클리어) show the sprites of the linked
## rows of the same skill that the original runs.
##   godot --headless --path <repo> --script res://tests/linked_effect_rows523_main_test.gd [-- --source523-pack=<root>]
## Data: every listed skill is a bound 523 skill with the same row pin, and
## names 1-3 other rows. Without the original archive (CI) nothing changes:
## no linked row is returned and the effect owner returns what it did before.
## With the archive installed (--source523-pack locally) every pin matches,
## a row with its own sprite field is never replaced, and a listed skill's
## effect owner returns a listed row whenever one selects an original effect.
## user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const LINKED := preload("res://scripts/skills/linked_effect_rows523.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const HOST := preload("res://scripts/maps/current523_host.gd")
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("LINKED_EFFECT_ROWS523_FAIL ", note)
	return ok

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

func run() -> void:
	snapshot_user("user://")
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
	var skills: Dictionary = LINKED.skills()
	var bound: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")).skills
	check(skills.size() >= 80, "linked skills listed " + str(skills.size()))
	for id: String in skills:
		var entry: Dictionary = skills[id]
		var binding: Dictionary = bound.get(id, {})
		check(not binding.is_empty() and int(binding.get("spell_id", -1)) == int(entry.get("spell_id", -2)) and str(binding.get("row_sha256", "")) == str(entry.get("row_sha256", "")), "listed skill has its bound row pin " + id)
		var rows: Array = entry.get("rows", [])
		check(rows.size() >= 1 and rows.size() <= 3, "1-3 linked rows " + id)
		for linked: Variant in rows:
			check(linked is Dictionary and int(linked.get("spell_id", -1)) > 0 and int(linked.spell_id) != int(entry.spell_id) and str(linked.get("row_sha256", "")).length() == 64, "linked row pin " + id)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	world.set_process(false)
	var service = world.original_skills
	var catalog = service.catalog
	var installed: bool = not LINKED.SOURCE_ROWS.not_installed()
	metrics["installed"] = installed
	var replaced: int = 0
	var pinned: int = 0
	for id: String in skills:
		var record: Dictionary = catalog.record_for(id)
		if record.is_empty(): continue
		var own: Dictionary = service._own_source_effect_row(record)
		var effect_row: Dictionary = service._current_source_effect_row(record)
		var linked: Array = LINKED.rows_for(id, own)
		if not installed:
			check(linked.is_empty() and effect_row == own, "unchanged without the original archive " + id)
			continue
		if own.is_empty(): continue
		check(not LINKED.has_sprite_field(own), "the skill's own row has no effect sprite field " + id)
		if check(linked.size() == skills[id].rows.size(), "every linked pin matches the installed archive " + id): pinned += 1
		var listed: Array = linked.map(func(row: Dictionary) -> int: return int(row.ID))
		var selectable: Array = linked.filter(func(row: Dictionary) -> bool: return service._row_has_original_effect(row))
		if selectable.is_empty():
			check(effect_row == own, "no selectable linked row keeps the own row " + id)
		else:
			check(effect_row == selectable[0] and int(effect_row.ID) in listed, "the first selectable linked row is the effect row " + id)
			replaced += 1
	metrics["pinned"] = pinned
	metrics["replaced"] = replaced
	# A row with its own sprite field is never replaced, even when listed.
	var energy: Dictionary = catalog.record_for("lm_0f78dd70d9994d34")
	var energy_row: Dictionary = service._own_source_effect_row(energy) if not energy.is_empty() else {}
	if installed and not energy_row.is_empty():
		check(LINKED.rows_for("lm_0f78dd70d9994d34", energy_row).is_empty() and service._current_source_effect_row(energy) == energy_row, "에너지 볼트 keeps its own row")
	world.queue_free()
	for i: int in 2: await process_frame
	LINKED.reset()
	restore_user("user://")
	print("LINKED_EFFECT_ROWS523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, bool(metrics.get("installed", false)), "linked effect rows pinned against the installed archive")))
	quit(0 if failures.is_empty() else 1)
