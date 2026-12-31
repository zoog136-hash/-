extends SceneTree
## Original 523 skill reuse timing (2026-11-30 skill audit, phone pack r4):
## - reference/local-design records bound to an original row kept their local
##   2 s (파이어 볼 500 ms, 콜 라이트닝 100 ms, 그레이터 힐 200 ms, 블레스드
##   아머 10 ms, 엘리멘탈 가디언 180 s vs 4.5 s, 버서커스 10 s vs 10 ms ...);
##   the user decision 2026-11-12 (CastDelay = own reuse delay) now covers them,
## - SpellChangeCastGroup: a class row with CastDelay > 0 replaces the delay
##   for that class (마법사 파이어 볼 400, 신성검사 세인트 크로스 4000); a row
##   with CastDelay 0 only moves the group,
## - a named SpellCastGroup (ID 6+) shares its reuse delay between the owned
##   skills in it (마법사 흑마법 322: 다크스타·블랙 핸드·버서커스); the generic
##   buckets 1-5 stay per skill (쇼크 스턴 8 s never blocks 에너지 볼트).
## Rows are numeric fixtures (no original resource). user:// is restored.
const PS523 = preload("res://scripts/skills/player_skills523.gd")
const QA := preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var user_files: Dictionary = {}

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_SOURCE_COOLDOWN523_FAIL ", note)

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

func timing_rules() -> void:
	var adapter = PS523.new()
	adapter.bindings = JSON.parse_string(FileAccess.get_file_as_string(PS523.BINDINGS_PATH))
	var fire_ball := {"row":{"ID":51,"CastDelay":500,"CastGroupID":1},"cast_groups":[{"CharacterClassID":3,"SpellClassID":51,"CastGroupID":1,"CastDelay":400}]}
	var wizard: Dictionary = adapter.source_cast_timing(fire_ball,"마법사")
	# The original rows need 매직 마스터 for it; without the tables the fixture's row is plain.
	if wizard.has("changed_cast"): check(wizard.delay_ms == 500 and wizard.changed_cast == {"needs":47372, "delay_ms":400, "group":1}, "마법사 파이어 볼: 400 with 매직 마스터 " + str(wizard))
	else: check(wizard.delay_ms == 400 and wizard.group == 1 and wizard.class_change, "마법사 파이어 볼: class CastDelay 400 " + str(wizard))
	var elf: Dictionary = adapter.source_cast_timing(fire_ball,"요정")
	check(elf.delay_ms == 500 and not elf.class_change, "요정 파이어 볼: SpellClass CastDelay 500 " + str(elf))
	var weakness := {"row":{"ID":372,"CastDelay":500,"CastGroupID":1},"cast_groups":[{"CharacterClassID":3,"SpellClassID":372,"CastGroupID":3,"CastDelay":0}]}
	var moved: Dictionary = adapter.source_cast_timing(weakness,"마법사")
	if moved.has("changed_cast"): check(moved.group == 1 and moved.changed_cast == {"needs":47372, "delay_ms":500, "group":3}, "마법사 위크니스: 특수스킬 with 매직 마스터 " + str(moved))
	else: check(moved.delay_ms == 500 and moved.group == 3 and not moved.class_change, "CastDelay 0 change row only moves the group " + str(moved))
	var cross := {"row":{"ID":118154,"CastDelay":6000,"CastGroupID":1},"cast_groups":[{"CharacterClassID":81,"SpellClassID":118154,"CastGroupID":1,"CastDelay":4000}]}
	var shorter: Dictionary = adapter.source_cast_timing(cross,"신성검사")
	check(int(shorter.changed_cast.delay_ms if shorter.has("changed_cast") else shorter.delay_ms) == 4000, "신성검사 세인트 크로스 4000")
	var plain: Dictionary = adapter.source_cast_timing({"row":{"ID":82,"CastDelay":8000,"CastGroupID":1},"cast_groups":[]},"기사")
	check(plain.delay_ms == 8000 and plain.group == 1, "쇼크 스턴 8000 in 일반 스킬")
	# Castable reference/local-design record: CastDelay replaces the local 2 s.
	var local := {"id":"lmref_fixture","activation":"active","cooldown":2.0,"source523":{"applied":[]}}
	adapter._apply_reference_cast_delay(local,{"delay_ms":500,"group":1})
	check(is_equal_approx(float(local.cooldown),0.5) and local.source523.time_policy == "SOURCE523_CASTDELAY_MS" and float(local.source523.host_cooldown_before) == 2.0, "local-design 파이어 볼: 2 s -> 0.5 s " + str(local))
	var zero := {"id":"lmref_fixture","activation":"active","cooldown":2.0,"source523":{"applied":[]}}
	adapter._apply_reference_cast_delay(zero,{"delay_ms":0,"group":1})
	check(float(zero.cooldown) == 2.0 and not zero.source523.has("time_policy"), "CastDelay 0 keeps the TWILIGHT 근사 delay")
	for blocked: Dictionary in [{"activation":"passive"},{"activation":"active","runtime_blocked":true},{"activation":"active","estimated523":{}}]:
		var record := {"id":"lmref_fixture","cooldown":2.0,"source523":{"applied":[]}}
		record.merge(blocked,true)
		adapter._apply_reference_cast_delay(record,{"delay_ms":500,"group":1})
		check(float(record.cooldown) == 2.0, "not applied to " + str(blocked))

func group_sharing() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world,"마법사"), "actual Main entry")
	# A resolved record carries its class's effective group.
	check(world.original_skills.cast_group_of({"source523":{"cast_group_effective":322}}) == 322, "resolved group read from source523")
	for i: int in 8: await process_frame
	world.set_process(false)
	var service = world.original_skills
	var catalog = service.catalog
	var picks: Array[Dictionary] = []
	for record: Dictionary in catalog.records:
		if str(record.get("activation","")) == "active" and not record.has("equipment_spell523") and catalog.permitted(record) and not str(record.get("name","")).is_empty():
			picks.append(record)
		if picks.size() == 3: break
	check(picks.size() == 3, "three active class skills")
	var saved: Dictionary = catalog.source523.profiles.duplicate()
	var saved_learned: Dictionary = catalog.learned.duplicate()
	# Two skills in the named group 322, one in 일반 스킬.
	for i: int in picks.size():
		catalog.source523.profiles[str(picks[i].id)] = {"row":{"ID":90000 + i,"CastDelay":6000,"CastGroupID":322 if i < 2 else 1}}
		catalog.learned[str(picks[i].id)] = 1
	service._cast_group_index_size = -1
	world.skill_cooldowns.clear()
	# The unresolved record: its group comes from the bound profile row.
	var resolved: Dictionary = picks[0]
	service.set_cooldown(resolved, 6.0)
	check(is_equal_approx(float(world.skill_cooldowns.get(str(picks[0].name),0)),6.0), "own reuse delay set")
	check(is_equal_approx(float(world.skill_cooldowns.get(str(picks[1].name),0)),6.0), "named cast group 322 shares the delay")
	check(float(world.skill_cooldowns.get(str(picks[2].name),0)) == 0.0, "일반 스킬 is not shared")
	world._tick_skill_cooldowns(6.1)
	check(float(world.skill_cooldowns.get(str(picks[1].name),0)) == 0.0, "the shared delay ends with the cast's")
	# A longer own delay of the peer is never shortened.
	world.skill_cooldowns[str(picks[1].name)] = 9.0
	service.set_cooldown(resolved, 3.0)
	check(is_equal_approx(float(world.skill_cooldowns[str(picks[1].name)]),9.0), "a longer remaining peer delay is kept")
	# Generic groups never share.
	world.skill_cooldowns.clear()
	for i: int in 2: catalog.source523.profiles[str(picks[i].id)] = {"row":{"ID":90000 + i,"CastDelay":8000,"CastGroupID":1}}
	service._cast_group_index_size = -1
	service.set_cooldown(picks[0], 8.0)
	check(float(world.skill_cooldowns.get(str(picks[1].name),0)) == 0.0, "일반 스킬 peers stay independent")
	# An unlearned peer is not marked.
	world.skill_cooldowns.clear()
	for i: int in 2: catalog.source523.profiles[str(picks[i].id)] = {"row":{"ID":90000 + i,"CastDelay":6000,"CastGroupID":322}}
	catalog.learned.erase(str(picks[1].id))
	service._cast_group_index_size = -1
	service.set_cooldown(picks[0], 6.0)
	check(not world.skill_cooldowns.has(str(picks[1].name)), "unlearned group peer untouched")
	catalog.source523.profiles = saved
	catalog.learned = saved_learned
	service._cast_group_index_size = -1
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")

func run() -> void:
	timing_rules()
	await group_sharing()
	print("SKILL_SOURCE_COOLDOWN523_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
