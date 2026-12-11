extends SceneTree
## Device report 523.1683 (2026-12-11, "다중타격 여전히 안 됨"): Elf Lv.69 with a
## bow, 트리플 애로우 on a quickslot (auto=false), 실드 (auto=true), auto
## combat, 신화 요정 transform. The combat log showed single "원거리 피해" lines.
##   godot --headless --path <repo> --script res://tests/triple_arrow_device523_main_test.gd [-- --source523-pack=<root>]
## Original basis: 트리플 애로우 (SpellClass 350) is ToggleOnSpellClassID 119642,
## whose buff 94182 has RepeatingSpellBehavior 120712 (SpellAttackMultiple 3,
## MPCost 15): switched ON, attacks become 3-arrow casts; OFF, normal attacks.
## Pack-free part: a multi-hit flight writes one combat-log line per hit and a
## single-hit skill none. Pack part, on actual Main through the production
## inputs (HUD quickslot signal, auto combat loop, card selection transform):
##   - auto combat with the toggle OFF casts no 트리플 애로우 (auto=false or
##     true): the device's single "원거리 피해" lines are normal attacks;
##   - a tap while an attack is in flight switches it ON (was refused with
##     "마법을 사용할 수 없는 상태입니다.");
##   - switched ON, untransformed and in 신화 요정 (BuffCard 11152), every cast
##     launches 3 flights and writes "n/3타" lines, one damage number per hit.
## Without the pack only the first part runs (PRESENCE.partial). user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const HOST := preload("res://scripts/maps/current523_host.gd")
const TRIPLE := "lm_b9f1605d690c64f7"
## The device's learned skills besides 트리플 애로우 (the two lmref_ ids are unnamed).
const DEVICE_LEARNED := ["텔레포트", "에너지 볼트", "블러드 투 소울", "라이트", "실드"]
## Original BuffCard 11152 "신화 요정" (BuffCardByClass 121/151, class 2).
const MYTHIC_ELF_CARD := 11152
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: TwilightWorld
var record: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("TRIPLE_ARROW_DEVICE523_FAIL ", note)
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

func first_weapon(type: String) -> Dictionary:
	for item: Variant in world.catalog_db.get("아이템", []):
		if not item is Dictionary or str(item.get("slot", "")) != "weapon" or bool(item.get("source_test_item", false)): continue
		if world._normalized_weapon_type(str(item.get("type", ""))) == type: return item
	return {}

func spawn(hp: int, offset: Vector2) -> TwilightMonster:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"자이언트 크로커다일","hp":hp,"ac":0,"atk":0,"speed":0}, world.player, world, null)
	target.hp = hp
	target.set_physics_process(false)
	target.global_position = world.player.global_position + offset
	return target

## Auto combat for `seconds`, then auto off until the flights in the air land.
func observe(target: TwilightMonster, seconds: float) -> Dictionary:
	var hits0: int = target.damage_hit_count
	var log0: int = world.hud.log_history.size()
	var serial: int = world.combat_vfx.emitted
	var events0: int = int(world.original_skills.event_counts.get(TRIPLE, 0))
	var numbers: Dictionary = {}
	var on_frames: int = 0
	var frames: int = int(seconds * 60)
	world.player.set_auto_enabled(true)
	for f: int in frames + 150:
		if f == frames: world.player.set_auto_enabled(false)
		await physics_frame
		if world.original_skills.progression.is_on(record): on_frames += 1
		for entry: Dictionary in world.combat_vfx.active:
			if str(entry.get("kind", "")) == "number" and int(entry.get("serial", -1)) >= serial: numbers[int(entry.serial)] = true
		if f > frames and world.pending_attack.is_empty() and world.combat_flights.flights.is_empty(): break
	var lines: Array = world.hud.log_history.slice(log0)
	var name: String = str(record.get("name", "트리플 애로우"))
	var normal: int = 0
	var per_hit: Dictionary = {}
	var misses: int = 0
	for line: String in lines:
		if line.begins_with(name + " · ") and line.ends_with("타 MISS"): misses += 1
		if line.contains(" 원거리 피해") and line.contains("사거리"): normal += 1
		for index: int in [1, 2, 3]:
			if line.begins_with(name + " · ") and line.contains(" %d/3타 " % index): per_hit[index] = int(per_hit.get(index, 0)) + 1
	return {"hits":target.damage_hit_count - hits0, "numbers":numbers.size(), "triple_damage_events":int(world.original_skills.event_counts.get(TRIPLE, 0)) - events0,
		"normal_log_lines":normal, "triple_miss_lines":misses, "triple_log_lines_by_hit":per_hit, "casts":int(per_hit.get(1, 0)),
		"on_frames":on_frames, "frames":frames, "log_sample":lines.slice(0, 8)}

## A cast launches its 3 flights and every flight writes its own line.
func check_triple(phase: String, shot: Dictionary) -> void:
	var by_hit: Dictionary = shot.triple_log_lines_by_hit
	check(int(shot.casts) >= 2, "%s: auto combat with 트리플 애로우 ON casts it (%d casts)" % [phase, int(shot.casts)])
	check(int(by_hit.get(2, 0)) == int(shot.casts) and int(by_hit.get(3, 0)) == int(shot.casts), "%s: every cast lands 3 flights with their own line (%s)" % [phase, str(by_hit)])
	var lines: int = int(by_hit.get(1, 0)) + int(by_hit.get(2, 0)) + int(by_hit.get(3, 0))
	check(int(shot.triple_damage_events) == lines - int(shot.triple_miss_lines), "%s: each triple damage event has its own line (%d events, %d lines, %d MISS)" % [phase, int(shot.triple_damage_events), lines, int(shot.triple_miss_lines)])
	check(int(shot.numbers) >= int(shot.hits), "%s: one damage number per landed hit (%d numbers, %d hits)" % [phase, int(shot.numbers), int(shot.hits)])

func audit_log_lines() -> void:
	var service = world.original_skills
	var target: TwilightMonster = spawn(1000000, Vector2(80, 0))
	var before: int = world.hud.log_history.size()
	service.log_multi_hit({"name":"검증 3연사", service.COMBAT_LOG_HIT:[2, 3]}, target, 41, true)
	service.log_multi_hit({"name":"검증 3연사", service.COMBAT_LOG_HIT:[3, 3]}, target, 0, false, true)
	service.log_multi_hit({"name":"검증 단타"}, target, 41, false)
	var lines: Array = world.hud.log_history.slice(before)
	metrics["pack_free_lines"] = lines
	check(lines == ["검증 3연사 · 자이언트 크로커다일 2/3타 41 피해 CRITICAL", "검증 3연사 · 자이언트 크로커다일 3/3타 MISS"], "multi-hit flights log one line per hit, single-hit skills none")
	target.queue_free()

func audit_device() -> void:
	var catalog = world.original_skills.catalog
	var progression = world.original_skills.progression
	record = catalog.record_for(TRIPLE)
	if not check(not record.is_empty(), "트리플 애로우 record"): return
	world.level = 69
	catalog.learned[TRIPLE] = 1
	var shield: Dictionary = catalog.record_for("실드")
	for name: String in DEVICE_LEARNED:
		var other: Dictionary = catalog.record_for(name)
		if not other.is_empty(): catalog.learned[str(other.id)] = 1
	var bow: Dictionary = first_weapon("활")
	if not check(not bow.is_empty(), "catalog bow"): return
	world._equip_or_acquire_item(bow)
	world.inventory["화살"] = 5000
	world.mp = world._effective_max_mp()
	check(catalog.enabled(record) and progression.repeat_skill(record).get("hits", 0) == 3, "Lv.69 Elf with a bow owns the 3-hit repeat toggle")
	world._on_quickslot_assignment_requested(0, "skill", TRIPLE)
	if not shield.is_empty(): world._on_quickslot_assignment_requested(1, "skill_auto", str(shield.id))
	metrics["quickslots"] = [world.quickslots[0], world.quickslots[1]]
	var target: TwilightMonster = spawn(1000000000, Vector2(120, 0))
	world.selected_monster = target
	# (1) Device state: auto=false, toggle OFF. Auto combat only attacks normally.
	var off: Dictionary = await observe(target, 6.0)
	metrics["auto_toggle_off_slot_auto_false"] = off
	check(int(off.triple_damage_events) == 0 and int(off.casts) == 0 and int(off.normal_log_lines) == int(off.hits) and int(off.hits) > 0,
		"toggle OFF: auto combat attacks normally, one '원거리 피해' line per hit (%d lines, %d hits)" % [int(off.normal_log_lines), int(off.hits)])
	# (2) auto=true does not switch a toggle either (auto_wants refuses toggles).
	world._on_quickslot_assignment_requested(0, "skill_auto", TRIPLE)
	var auto_slot: Dictionary = await observe(target, 4.0)
	metrics["auto_toggle_off_slot_auto_true"] = auto_slot
	check(int(auto_slot.on_frames) == 0 and int(auto_slot.triple_damage_events) == 0, "an auto=true quickslot never switches 트리플 애로우 ON")
	world._on_quickslot_assignment_requested(0, "skill", TRIPLE)
	# (3) The tap: the HUD quickslot signal while a normal attack is in flight.
	world.player.set_auto_enabled(true)
	var pending: bool = false
	for frame: int in 240:
		await physics_frame
		if not world.pending_attack.is_empty(): pending = true; break
	check(pending, "auto combat has an attack in flight")
	world.hud.message_label.text = ""
	world.hud.quickslot_pressed.emit(0)
	for frame: int in 3: await process_frame
	metrics["tap_during_attack"] = {"pending":pending, "message":str(world.hud.message_label.text), "on":progression.is_on(record)}
	check(progression.is_on(record), "a tap during an attack in flight switches 트리플 애로우 ON (message '%s')" % str(world.hud.message_label.text))
	if not progression.is_on(record):
		world.player.set_auto_enabled(false)
		for frame: int in 120:
			await physics_frame
			if world.pending_attack.is_empty(): break
		world.hud.quickslot_pressed.emit(0)
		for frame: int in 3: await process_frame
	if not check(progression.is_on(record), "트리플 애로우 ON through the quickslot"): return
	world.mp = world._effective_max_mp()
	var on: Dictionary = await observe(target, 8.0)
	metrics["auto_toggle_on"] = on
	check_triple("untransformed", on)
	# (4) 신화 요정 through the production card selection.
	var card: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary and int(value.get("source_card_id", -1)) == MYTHIC_ELF_CARD: card = value; break
	if not check(not card.is_empty(), "original 신화 요정 card %d" % MYTHIC_ELF_CARD): return
	var owned: Dictionary = world.card_draw_fusion.owned.get("변신", {})
	owned[world.CARD_DRAW_FUSION.card_id(card)] = true
	world.card_draw_fusion.owned["변신"] = owned
	check(world._select_catalog_card("변신", card) and int(world.equipped_catalog.get("변신", {}).get("source_card_id", -1)) == MYTHIC_ELF_CARD, "신화 요정 transform selected")
	check(str(world.equipped_items.get("weapon", {}).get("name", "")) == str(bow.name), "the bow stays worn in 신화 요정")
	world.mp = world._effective_max_mp()
	var mythic: Dictionary = await observe(target, 8.0)
	metrics["auto_toggle_on_mythic_elf"] = mythic
	check_triple("신화 요정", mythic)
	target.queue_free()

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
	if world.get("field_population") != null: world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children(): mob.queue_free()
	await process_frame
	audit_log_lines()
	var installed: bool = PRESENCE.definitions() and not world.original_skills.catalog.source523.profiles.is_empty()
	metrics["installed"] = installed
	if installed: await audit_device()
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("TRIPLE_ARROW_DEVICE523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "metrics":metrics}, installed, "device 트리플 애로우 setup on actual Main")))
	quit(0 if failures.is_empty() else 1)
