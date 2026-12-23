extends SceneTree
## Common 523 skill fixes on actual Main (audit 2026-12-11, docs/audit/
## SKILL_AUDIT523_20261211.md: "트리플 애로우 하나만 보지 말고 전체로").
##   godot --headless --path <repo> --script res://tests/skill_common523_main_test.gd [-- --source523-pack=<root>]
## Pack-free: every skill hit (single hit, approximated child hit) and every
## status result writes one combat-log line, a multi-hit flight hit keeps its
## "n/m타" line. Pack: a toggle_proc / local_toggle toggle switches ON while an
## attack is pending; a public-profile record bound to an original row takes
## the row's base + dice, SpellAttackMultiple and CastRange × 32 (파이어 볼);
## a native record whose damage spell has SpellWeaponBasedDamage (하울) and an
## approximated child with it (블레이드 스턴) roll the weapon attack plus the
## dice. Without the pack only the first part runs (PRESENCE.partial).
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const HOST := preload("res://scripts/maps/current523_host.gd")
const SOURCE_ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const CYCLONE := "lmref_8d35ed15be816721" # 요정 사이클론 (toggle_proc)
const BLOODY_CLAW := "lmref_c094ab3cf2916b1c" # 다크엘프 블러디 크로우 (local_toggle)
const FIREBALL := "lmref_8ab6990d2c20cb23" # 마법사 파이어 볼 (local design, SpellClass 51)
const HOWL := "lm_3e85ef069e985c91" # 광전사 하울 (native, 48551 → 114342 SpellWeaponBasedDamage)
const BLADE_STUN := "lmref_e4a1c71950a0e431" # 기사 블레이드 스턴 (approximated)
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: TwilightWorld

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_COMMON523_FAIL ", note)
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

func spawn(hp: int, offset: Vector2 = Vector2(60, 0)) -> TwilightMonster:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"Common probe","hp":hp,"ac":0}, world.player, world, null)
	target.hp = hp
	target.set_physics_process(false)
	target.global_position = world.player.global_position + offset
	return target

func log_lines_since(count: int) -> Array:
	var history: Array = world.hud.get("log_history")
	return history.slice(maxi(0, count)) if history != null else []

## The HUD keeps the last 120 lines: start each count from an empty history.
func log_count() -> int:
	var history: Variant = world.hud.get("log_history")
	if history is Array: (history as Array).clear()
	return 0

## Pack-free: one combat-log line per skill hit and per status result.
func audit_logs() -> void:
	var service = world.original_skills
	var target: TwilightMonster = spawn(1000000000)
	var before: int = log_count()
	service.deal_damage({"id":"common_probe","name":"공용 프로브","power":10,"attack_type":"magic","shape":"single"}, target)
	var lines: Array = log_lines_since(before)
	check(lines.size() == 1 and str(lines[0]).begins_with("공용 프로브 · ") and str(lines[0]).contains(" 피해"), "a single skill hit writes one log line: %s" % str(lines))
	before = log_count()
	service.deal_damage({"id":"common_probe","name":"공용 프로브","power":10,"attack_type":"magic","shape":"single", service.COMBAT_LOG_HIT:[2, 3]}, target)
	lines = log_lines_since(before)
	check(lines.size() == 1 and str(lines[0]).contains(" 2/3타 "), "a multi-hit flight hit keeps its n/m타 line: %s" % str(lines))
	before = log_count()
	service.approx_cast_child("common_probe_child", {"effect":"damage","base":5,"number":1,"sides":4,"attack_type":"magic","hits":3}, target)
	check(log_lines_since(before).size() == 3, "each approximated child hit writes its own line, got %d" % log_lines_since(before).size())
	before = log_count()
	if service.has_method("log_skill_effect"): service.log_skill_effect({"name":"공용 프로브"}, target, false)
	check(log_lines_since(before).size() == 1 and str(log_lines_since(before)[0]).ends_with("저항"), "a status result writes one line")
	# Bounded cost of the per-hit line: the whole hit vs the log line alone
	# (200 each, after the warm-up hits above created the shared pools).
	for i: int in 20: service.deal_damage({"id":"common_probe","name":"공용 프로브","power":1,"attack_type":"magic","shape":"single"}, target)
	var memory_before: int = OS.get_static_memory_usage()
	var started: int = Time.get_ticks_usec()
	for i: int in 200: service.deal_damage({"id":"common_probe","name":"공용 프로브","power":1,"attack_type":"magic","shape":"single"}, target)
	metrics["hit_with_log_usec_avg"] = float(Time.get_ticks_usec() - started) / 200.0
	metrics["hit_static_memory_delta_bytes"] = OS.get_static_memory_usage() - memory_before
	# A second batch: the per-hit cost stays bounded (no growth with the hit count).
	memory_before = OS.get_static_memory_usage()
	for i: int in 200: service.deal_damage({"id":"common_probe","name":"공용 프로브","power":1,"attack_type":"magic","shape":"single"}, target)
	metrics["hit_static_memory_delta_second_200_bytes"] = OS.get_static_memory_usage() - memory_before
	memory_before = OS.get_static_memory_usage()
	started = Time.get_ticks_usec()
	for i: int in 200: service.log_multi_hit({"name":"공용 프로브"}, target, 1, false)
	metrics["log_line_usec_avg"] = float(Time.get_ticks_usec() - started) / 200.0
	metrics["log_line_static_memory_delta_bytes"] = OS.get_static_memory_usage() - memory_before
	memory_before = OS.get_static_memory_usage()
	for i: int in 200: service.log_multi_hit({"name":"공용 프로브"}, target, 1, false)
	metrics["log_line_static_memory_delta_second_200_bytes"] = OS.get_static_memory_usage() - memory_before
	check((world.hud.get("log_history") as Array).size() <= 120, "the log history stays bounded after 400 more lines")
	await process_frame
	started = Time.get_ticks_usec()
	await process_frame
	metrics["frame_usec_after_hits"] = Time.get_ticks_usec() - started
	var history: Variant = world.hud.get("log_history")
	check(history is Array and (history as Array).size() <= 120, "the log history stays bounded (120)")
	target.queue_free()

func learn(ids: Array) -> void:
	var catalog = world.original_skills.catalog
	for id: String in ids: catalog.learned[id] = 1
	catalog.revision += 1

func enter(job: String) -> bool:
	var ok: bool = QA.enter_game(world, job)
	world.level = 90
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	return ok

func leave_village() -> bool:
	if not world._skill_zone_blocked(): return true
	for slot: Dictionary in world.field_population.slots:
		var rect: Variant = slot.region.get("source_rect")
		if not rect is Rect2i: continue
		world.player.global_position = world.field_map.cell_to_world((rect as Rect2i).get_center() - world.field_map.coordinates.origin)
		if not world._skill_zone_blocked(): return true
	return false

## Pack: toggles switch ON while an attack is pending.
func audit_toggles() -> void:
	var service = world.original_skills
	for pair: Array in [["요정", CYCLONE], ["다크엘프", BLOODY_CLAW]]:
		if not check(enter(str(pair[0])), "enter %s" % pair[0]): continue
		await process_frame
		# The start is in a village, where no skill is admitted.
		if not check(leave_village(), "a hunting field for %s" % pair[0]): continue
		learn([pair[1]])
		var record: Dictionary = service.catalog.record_for(str(pair[1]))
		if not check(not record.is_empty(), "%s record exists" % pair[1]): continue
		var resolved: Dictionary = service.catalog.resolve(record)
		check(str(resolved.get("mode", "")) in ["toggle_proc", "local_toggle"], "%s is a toggle (%s)" % [record.get("name"), resolved.get("mode")])
		var idle_ready: bool = service.ready(record, false)
		world.pending_attack = {"id":987654, "kind":"melee", "generation":world.combat_generation}
		var busy_ready: bool = service.ready(record, false)
		world.pending_attack = {}
		metrics["toggle_ready_" + str(record.get("name"))] = [idle_ready, busy_ready]
		# 블러디 크로우 may still need its own weapon here (idle refusal is not
		# this check's concern): only the pending attack must not change it.
		var why: String = ""
		if not busy_ready:
			world.pending_attack = {"id":987654, "kind":"melee", "generation":world.combat_generation}
			service.ready(record, true)
			why = str(world.hud.get("message_text")) if world.hud.get("message_text") != null else ""
			world.pending_attack = {}
		metrics["toggle_refusal_" + str(record.get("name"))] = why
		check(busy_ready == idle_ready and (idle_ready or str(pair[1]) == BLOODY_CLAW), "%s ON is not refused while an attack is pending (idle %s, busy %s)" % [record.get("name"), idle_ready, busy_ready])

## Pack: row values on public-profile / local-design records, weapon attacks.
func audit_rows() -> void:
	var service = world.original_skills
	var source = service.catalog.source523
	if check(enter("마법사"), "enter 마법사"):
		await process_frame
		learn([FIREBALL])
		var fire: Dictionary = service.catalog.resolve(service.catalog.record_for(FIREBALL))
		var row: Dictionary = SOURCE_ROWS.row("SpellClass", 51)
		var damage: Dictionary = source.original_damage_values(51)
		metrics["fireball"] = {"power":fire.get("power"), "dice":fire.get("source_damage_dice"), "range":fire.get("range"), "hits":fire.get("hits"), "applied":fire.get("source523", {}).get("reference_row_values")}
		check(not damage.is_empty() and int(fire.get("power", -1)) == int(damage.base) and fire.get("source_damage_dice") is Dictionary \
			and int(fire.source_damage_dice.number) == int(damage.number) and int(fire.source_damage_dice.sides) == int(damage.sides), "파이어 볼 deals the row base + dice (%s)" % str(metrics.fireball))
		check(is_equal_approx(float(fire.get("range", 0)), float(row.CastRange) * 32.0), "파이어 볼 range is CastRange %d × 32, got %s" % [int(row.CastRange), str(fire.get("range"))])
	if check(enter("광전사"), "enter 광전사"):
		await process_frame
		learn([HOWL])
		var howl: Dictionary = service.catalog.resolve(service.catalog.record_for(HOWL))
		metrics["howl"] = {"weapon_based":howl.get("source523_weapon_based", false), "dice":howl.get("source_damage_dice"), "power":howl.get("power")}
		check(bool(howl.get("source523_weapon_based", false)) and howl.get("source_damage_dice") is Dictionary, "하울 hits are a weapon attack plus its row dice (%s)" % str(metrics.howl))
		var target: TwilightMonster = spawn(1000000000, Vector2(40, 0))
		var before_hp: int = target.hp
		var before: int = log_count()
		world.rng.seed = 3
		service.deal_damage(howl, target)
		metrics["howl_hit"] = {"hp_lost":before_hp - target.hp, "lines":log_lines_since(before)}
		check(target.hp < before_hp, "a weapon-based 하울 hit lands (%s)" % str(metrics.howl_hit))
		check(log_lines_since(before).size() >= 1, "a weapon-based 하울 hit logs")
		target.queue_free()
	if check(enter("기사"), "enter 기사"):
		await process_frame
		learn([BLADE_STUN])
		var blade: Dictionary = service.catalog.resolve(service.catalog.record_for(BLADE_STUN))
		var weapon_nodes: int = 0
		var cursor: Dictionary = blade.get("approx_child", {})
		while not cursor.is_empty():
			if bool(cursor.get("weapon_based", false)): weapon_nodes += 1
			cursor = cursor.get("next", {})
		metrics["blade_stun_weapon_nodes"] = weapon_nodes
		check(weapon_nodes >= 1, "블레이드 스턴's approximated damage carries its weapon flag (%d nodes)" % weapon_nodes)

func run() -> void:
	snapshot_user("user://")
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "요정"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	if world.get("field_population") != null: world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children(): mob.queue_free()
	await process_frame
	world.level = 90
	await audit_logs()
	var installed: bool = PRESENCE.definitions() and not world.original_skills.catalog.source523.profiles.is_empty()
	metrics["installed"] = installed
	if installed:
		await audit_toggles()
		await audit_rows()
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("SKILL_COMMON523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "metrics":metrics}, installed, "common 523 skill fixes (log, toggle, row values, weapon attack) on actual Main")))
	quit(0 if failures.is_empty() else 1)
