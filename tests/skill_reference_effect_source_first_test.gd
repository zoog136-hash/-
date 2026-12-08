extends SceneTree
## 2026-11-30 skill audit (phone pack r4): a skill whose original SpellClass row
## selects an original effect (블레스드 아머, 프로즌 클라우드, 쉐도우 스텝,
## 드래곤 아머, 어쏘리티, 트루 타겟, 고스트 셰이프 ...) also drew the TWILIGHT
## procedural ring on the stages its row leaves empty (cast/success). The
## original comes first: such a skill shows only its original sprites. A skill
## whose row has no original effect keeps its TWILIGHT effect.
## Actual Main without the private pack; the row check is seeded the way a
## successful original selection records it. user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var user_files: Dictionary = {}

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_REFERENCE_EFFECT_SOURCE_FIRST_FAIL ", note)

func _initialize() -> void: run.call_deferred()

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
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func live_reference(service) -> int:
	var effects: Variant = service.vfx.get("reference_effects")
	return (effects.live as Array).size() if is_instance_valid(effects) else 0

func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world,"요정"), "actual Main entry")
	for i: int in 8: await process_frame
	world.set_process(false)
	var service = world.original_skills
	var catalog = service.catalog
	var record: Dictionary = {}
	for candidate: Dictionary in catalog.records:
		if candidate.has("reference_visual523") and str(candidate.get("activation","")) == "active":
			record = candidate
			break
	check(not record.is_empty(), "a skill with a TWILIGHT reference effect")
	var saved: Dictionary = catalog.source523.profiles.duplicate()
	var point: Vector2 = world.player.global_position
	# No original row: nothing is drawn (user rule 2026-12-08: original
	# effects only; the TWILIGHT reference shapes never stand in).
	var before: int = live_reference(service)
	service._emit_verified_source_effect(record, "cast", point)
	check(live_reference(service) == before, "no original row: no TWILIGHT effect")
	# An original row without any effect sprite: still the TWILIGHT effect.
	var row: Dictionary = {"ID":91001,"CasterEffectSpriteID":0,"EffectSpriteID":0,"EffectExplosionSpriteID":0,"SuccessEffectSpriteID":0,"FailEffectSpriteID":0,"CriticalEffectSpriteID":0}
	check(not service._row_has_original_effect(row), "a row without sprites selects nothing")
	# A row that selected an original effect: no TWILIGHT effect on its empty stages.
	var source_row: Dictionary = row.duplicate()
	source_row["ID"] = 91002
	source_row["EffectSpriteID"] = 15934
	service._rows_with_original_effect[91002] = true
	check(service._row_has_original_effect(source_row), "a row that selected an original effect")
	catalog.source523.profiles[str(record.id)] = {"row":source_row}
	# _current_source_effect_row admits a pinned compiled profile only.
	var sha_before: String = str(catalog.source523.active_sha256)
	catalog.source523.active_sha256 = "f".repeat(64)
	check(service._current_source_effect_row(record) == source_row, "the bound original row is read")
	before = live_reference(service)
	for stage: String in ["cast","success","fail","impact"]:
		service._emit_verified_source_effect(record, stage, point + Vector2(40 * stage.length(), 0))
	check(live_reference(service) == before, "original row: no TWILIGHT effect beside the original")
	catalog.source523.active_sha256 = sha_before
	catalog.source523.profiles = saved
	service._rows_with_original_effect.erase(91002)
	before = live_reference(service)
	service._emit_verified_source_effect(record, "cast", point + Vector2(0, 90))
	check(live_reference(service) == before, "row removed: still no TWILIGHT effect")
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("SKILL_REFERENCE_EFFECT_SOURCE_FIRST_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"record":str(record.get("name",""))}))
	quit(0 if failures.is_empty() else 1)
