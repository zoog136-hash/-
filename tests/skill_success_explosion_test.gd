extends SceneTree
## 2026-11-30 skill effect recount: a spell that lands without an impact event
## (a debuff or a self buff: 플링 AC 감소 16203, 위크 엘리멘탈 26339, 다크
## 블레이드 17256, 헤라클레스 28363) showed nothing when its original row's
## only target sprite is EffectExplosionSpriteID. Its "success" now plays that
## explosion, once per skill, point and frame together with an impact event.
##   godot --headless --path <repo> --script res://tests/skill_success_explosion_test.gd
## Actual Main without the private pack. user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
const SERVICE := preload("res://scripts/skills/skill_service.gd")
var checks: int = 0
var failures: Array[String] = []
var user_files: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_SUCCESS_EXPLOSION_FAIL ", note)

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
	# Rows as the original SpellClass declares them (only the effect fields matter).
	var explosion_only := {"ID":86901, "EffectSpriteID":0, "EffectExplosionSpriteID":16203, "SuccessEffectSpriteID":0}
	var pair := {"ID":95302, "EffectSpriteID":26339, "EffectExplosionSpriteID":26339, "SuccessEffectSpriteID":0}
	var own_success := {"ID":45182, "EffectSpriteID":0, "EffectExplosionSpriteID":0, "SuccessEffectSpriteID":11733}
	var both := {"ID":1, "EffectSpriteID":0, "EffectExplosionSpriteID":10, "SuccessEffectSpriteID":11}
	check(SERVICE.success_lands_explosion(explosion_only, "success"), "explosion-only row lands on success")
	check(SERVICE.success_lands_explosion(pair, "success"), "flight/explosion pair lands its explosion on success")
	check(not SERVICE.success_lands_explosion(own_success, "success"), "a row with its own success sprite keeps it")
	check(not SERVICE.success_lands_explosion(both, "success"), "SuccessEffectSpriteID wins over the explosion")
	check(not SERVICE.success_lands_explosion(explosion_only, "cast") and not SERVICE.success_lands_explosion(explosion_only, "fail"), "only the success stage")
	check(not SERVICE.success_lands_explosion({}, "success"), "no row, nothing")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	for i: int in 8: await process_frame
	world.set_process(false)
	var service = world.original_skills
	# Same skill, point and frame: the second request reuses the first result.
	var skill := {"id":"skill_success_explosion_test"}
	var point: Vector2 = world.player.global_position
	var first: bool = service._emit_explosion(skill, explosion_only, point)
	var key: String = service._explosion_key
	var second: bool = service._emit_explosion(skill, explosion_only, point)
	check(second == first and service._explosion_key == key, "impact and success of one hit show one explosion")
	await process_frame
	service._emit_explosion(skill, explosion_only, point)
	check(service._explosion_key != key, "a later frame shows it again")
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("SKILL_SUCCESS_EXPLOSION_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
