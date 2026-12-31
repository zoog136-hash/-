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
##     launches 3 flights and writes "n/3타" lines, one damage number per hit;
##   - cadence (2026-12-11 "원본대로" + "트리플 애로우 쿨타임은 0.5초"): 120712
##     has no ApplyCastDelayToRepeatingSpell, so every attack while ON is the
##     triple, every 0.5 s (사용자 확인(원본 플레이 관찰)); MPCost 15 per cast;
##     MP below 15 falls back to normal attacks; each arrow is a ranged weapon
##     attack (no SpellDamageBase), close to a normal hit; frame time and
##     memory are recorded; 포우 슬레이어 keeps its CastDelay 2.0 s
##     (ApplyCastDelayToRepeatingSpell 1);
##   - range (follow-up): CastRange 10 cells, OverridePlanAttackRange 10 while
##     ON (11 cells: no cast), 포우 슬레이어 IsAttackRange = weapon range;
##     cast buffs 53011 (RangeDamage by spell level, 0 at level 0) and 76538
##     (+35 for 4 attacks, ChainSword).
## Without the pack only the first part runs (PRESENCE.partial). user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const PREVIEW := preload("res://scripts/animation/original_source_preview.gd")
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
## Mean non-critical normal ranged hit per phase (toggle OFF windows).
var normal_reference: Dictionary = {}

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
	# The HUD keeps only the last 120 lines: collect each frame's new lines.
	var lines: Array = []
	world.hud.log_history.clear()
	var serial: int = world.combat_vfx.emitted
	var events0: int = int(world.original_skills.event_counts.get(TRIPLE, 0))
	var numbers: Dictionary = {}
	var on_frames: int = 0
	var frames: int = int(seconds * 60)
	var hp0: int = target.hp
	var mp_spent: int = 0
	var last_mp: int = world.mp
	var frame_ms: Array = []
	await releases_end()
	var releases: Dictionary = {}
	var releases_peak: int = 0
	var nodes0: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var nodes_peak: int = nodes0
	var memory0: int = OS.get_static_memory_usage()
	world.player.set_auto_enabled(true)
	for f: int in frames + 150:
		if f == frames: world.player.set_auto_enabled(false)
		await physics_frame
		if f < frames:
			frame_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
			if world.mp < last_mp: mp_spent += last_mp - world.mp
			last_mp = world.mp
		lines.append_array(world.hud.log_history)
		world.hud.log_history.clear()
		nodes_peak = maxi(nodes_peak, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		if world.original_skills.progression.is_on(record): on_frames += 1
		var playing: Array = release_pictures()
		releases_peak = maxi(releases_peak, playing.size())
		for node: Node in playing: releases[node.get_instance_id()] = true
		for entry: Dictionary in world.combat_vfx.active:
			if str(entry.get("kind", "")) == "number" and int(entry.get("serial", -1)) >= serial: numbers[int(entry.serial)] = true
		if f > frames and world.pending_attack.is_empty() and world.combat_flights.flights.is_empty(): break
	var ended_after: int = await releases_end()
	var dealt: int = hp0 - target.hp
	var name: String = str(record.get("name", "트리플 애로우"))
	var normal: int = 0
	var normal_damage: Array = []
	var triple_damage: Array = []
	var number := RegEx.create_from_string("(\\d+) (원거리 피해 · 사거리|피해$)")
	for line: String in lines:
		if line.contains("CRITICAL"): continue
		var found := number.search(line)
		if found == null: continue
		if line.begins_with(name + " · "): triple_damage.append(int(found.get_string(1)))
		elif line.contains(" 원거리 피해"): normal_damage.append(int(found.get_string(1)))
	frame_ms.sort()
	var per_hit: Dictionary = {}
	var misses: int = 0
	for line: String in lines:
		if line.begins_with(name + " · ") and line.ends_with("타 MISS"): misses += 1
		if line.contains(" 원거리 피해") and line.contains("사거리"): normal += 1
		for index: int in [1, 2, 3]:
			if line.begins_with(name + " · ") and line.contains(" %d/3타 " % index): per_hit[index] = int(per_hit.get(index, 0)) + 1
	return {"hits":target.damage_hit_count - hits0, "numbers":numbers.size(), "triple_damage_events":int(world.original_skills.event_counts.get(TRIPLE, 0)) - events0,
		"normal_log_lines":normal, "triple_miss_lines":misses, "triple_log_lines_by_hit":per_hit, "casts":int(per_hit.get(1, 0)),
		"on_frames":on_frames, "frames":frames, "log_sample":lines.slice(0, 8),
		"casts_per_8s":snappedf(float(per_hit.get(1, 0)) * 8.0 / seconds, 0.01), "damage_dealt":dealt, "dps":snappedf(float(dealt) / seconds, 0.1),
		"mean_triple_hit":_mean(triple_damage), "mean_normal_hit":_mean(normal_damage), "triple_hits_non_crit":triple_damage.size(), "normal_hits_non_crit":normal_damage.size(),
		"mp_spent":mp_spent, "frame_ms_avg":snappedf(_mean_f(frame_ms), 0.001), "frame_ms_p95":snappedf(float(frame_ms[int(frame_ms.size() * 0.95)]) if not frame_ms.is_empty() else 0.0, 0.001),
		"frame_ms_max":snappedf(float(frame_ms.back()) if not frame_ms.is_empty() else 0.0, 0.001),
		"nodes_before":nodes0, "nodes_peak":nodes_peak, "nodes_after":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"static_memory_delta_bytes":OS.get_static_memory_usage() - memory0, "release_pictures":[releases.size(), releases_peak], "releases_ended_after_frames":ended_after}

## The release pictures (Sprite 24553, one per arrow, 24 frames each) playing on
## the player. The phone's prepared picture draws them with 3 nodes each, so the
## last volley's 3 pictures are 9 nodes that must go by themselves.
func release_pictures() -> Array:
	return world.player.get_children().filter(func(node: Node) -> bool:
		return node is PREVIEW and node._is_overlay and int(node._record.get("source_sprite_id", 0)) == 24553)

## A critical hit's own picture (Sprite 16019, 5 nodes) also ends by itself. Two
## of the last volley were still counted as left over once in about 20 runs.
func critical_pictures() -> Array:
	return world.player.get_children().filter(func(node: Node) -> bool:
		return node is PREVIEW and node._is_overlay and int(node._record.get("source_sprite_id", 0)) == 16019)

func releases_end() -> int:
	for frame: int in 60:
		if release_pictures().is_empty() and critical_pictures().is_empty(): return frame
		await physics_frame
	return -1

static func _mean(values: Array) -> float:
	if values.is_empty(): return 0.0
	var total: int = 0
	for value: int in values: total += value
	return snappedf(float(total) / values.size(), 0.01)

static func _mean_f(values: Array) -> float:
	if values.is_empty(): return 0.0
	var total: float = 0.0
	for value: float in values: total += value
	return total / values.size()

## A cast launches its 3 flights and every flight writes its own line.
func check_triple(phase: String, shot: Dictionary) -> void:
	var by_hit: Dictionary = shot.triple_log_lines_by_hit
	check(int(shot.casts) >= 2, "%s: auto combat with 트리플 애로우 ON casts it (%d casts)" % [phase, int(shot.casts)])
	check(int(by_hit.get(2, 0)) == int(shot.casts) and int(by_hit.get(3, 0)) == int(shot.casts), "%s: every cast lands 3 flights with their own line (%s)" % [phase, str(by_hit)])
	var lines: int = int(by_hit.get(1, 0)) + int(by_hit.get(2, 0)) + int(by_hit.get(3, 0))
	check(int(shot.triple_damage_events) == lines - int(shot.triple_miss_lines), "%s: each triple damage event has its own line (%d events, %d lines, %d MISS)" % [phase, int(shot.triple_damage_events), lines, int(shot.triple_miss_lines)])
	check(int(shot.numbers) >= int(shot.hits), "%s: one damage number per landed hit (%d numbers, %d hits)" % [phase, int(shot.numbers), int(shot.hits)])
	# Cadence (2026-12-11): no ApplyCastDelayToRepeatingSpell on 120712, so every
	# attack while ON is 트리플 애로우, every 0.5 s (사용자 확인(원본 플레이 관찰)).
	check(int(shot.normal_log_lines) == 0, "%s: while ON every attack is 트리플 애로우 (%d normal attacks)" % [phase, int(shot.normal_log_lines)])
	check(int(shot.casts) >= 14 and int(shot.casts) <= 17, "%s: 트리플 애로우 every 0.5 s while ON (%d casts in 8 s)" % [phase, int(shot.casts)])
	var cost: int = world.STAT_EFFECTS523.skill_mp(world, {"mp":15}) # MPCost 15 less the INT reduction
	check(absi(int(shot.mp_spent) - cost * int(shot.casts)) <= cost, "%s: original MPCost 15 per cast (%d MP for %d casts)" % [phase, int(shot.mp_spent), int(shot.casts)])
	# No SpellDamageBase on 120712 (SpellAttackType 2): each arrow is a ranged weapon attack.
	var normal: float = float(normal_reference.get(phase, 0.0))
	check(normal > 0.0 and absf(float(shot.mean_triple_hit) - normal) <= normal * 0.15, "%s: an arrow deals a normal ranged hit (arrow %.1f, normal %.1f)" % [phase, float(shot.mean_triple_hit), normal])
	check(int(shot.nodes_after) - int(shot.nodes_before) <= 8 and int(shot.nodes_peak) - int(shot.nodes_before) <= 96, "%s: bounded nodes at the 0.5 s cadence (%d -> peak %d -> %d)" % [phase, int(shot.nodes_before), int(shot.nodes_peak), int(shot.nodes_after)])
	# One release picture per arrow, never more than one volley at once, all gone within 1 s.
	var shown: Array = shot.release_pictures
	check(int(shown[0]) <= 3 * (int(shot.casts) + 1) and int(shown[1]) <= 3 and int(shot.releases_ended_after_frames) >= 0, "%s: release pictures end by themselves (%s shown and at once, gone after %d frames)" % [phase, str(shown), int(shot.releases_ended_after_frames)])

func audit_log_lines() -> void:
	var service = world.original_skills
	var target: TwilightMonster = spawn(1000000, Vector2(80, 0))
	var before: int = world.hud.log_history.size()
	service.log_multi_hit({"name":"검증 3연사", service.COMBAT_LOG_HIT:[2, 3]}, target, 41, true)
	service.log_multi_hit({"name":"검증 3연사", service.COMBAT_LOG_HIT:[3, 3]}, target, 0, false, true)
	service.log_multi_hit({"name":"검증 단타"}, target, 41, false)
	var lines: Array = world.hud.log_history.slice(before)
	metrics["pack_free_lines"] = lines
	# Since the common 523 skill fix every skill hit writes its line: a
	# multi-hit flight keeps "n/m타", a single hit has none.
	check(lines == ["검증 3연사 · 자이언트 크로커다일 2/3타 41 피해 CRITICAL", "검증 3연사 · 자이언트 크로커다일 3/3타 MISS", "검증 단타 · 자이언트 크로커다일 41 피해"], "multi-hit flights log one line per hit, a single hit logs one line without n/m타")
	target.queue_free()
	# A cast buff (BuffRemoveAttackCount 4, RangeDamage 2) adds to 4 landed ranged attacks, then ends.
	var progression = service.progression
	progression.attack_buff = {"active":true, "range_damage":2, "additional":0, "chance":0.0, "weapon_types":[], "attacks":4, "left":4}
	var added: Array = []
	for i: int in 5: added.append(progression.consume_attack_buff("ranged"))
	metrics["pack_free_attack_buff"] = added
	check(added == [2, 2, 2, 2, 0] and progression.attack_buff.is_empty(), "a 4-attack cast buff adds to exactly 4 attacks (%s)" % str(added))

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
	metrics["attack_range_cells_toggle_off"] = world._current_attack_range_cells()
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
	normal_reference["untransformed"] = float(off.mean_normal_hit)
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
	await settle()
	world.mp = world._effective_max_mp()
	var on: Dictionary = await observe(target, 8.0)
	metrics["auto_toggle_on"] = on
	check_triple("untransformed", on)
	await audit_range(target)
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
	# Normal hits in 신화 요정 (toggle switched OFF and back ON through the quickslot).
	await settle()
	world.hud.quickslot_pressed.emit(0)
	for frame: int in 3: await process_frame
	check(not progression.is_on(record), "트리플 애로우 OFF through the quickslot")
	var mythic_off: Dictionary = await observe(target, 4.0)
	metrics["auto_toggle_off_mythic_elf"] = mythic_off
	normal_reference["신화 요정"] = float(mythic_off.mean_normal_hit)
	world.hud.quickslot_pressed.emit(0)
	for frame: int in 3: await process_frame
	check(progression.is_on(record), "트리플 애로우 ON again through the quickslot")
	await settle()
	world.mp = world._effective_max_mp()
	var mythic: Dictionary = await observe(target, 8.0)
	metrics["auto_toggle_on_mythic_elf"] = mythic
	check_triple("신화 요정", mythic)
	# MP below the original MPCost 15: no cast and no MP spent; the attack stays
	# a normal attack (TWILIGHT; the original out-of-MP behaviour is not in the rows).
	await settle()
	world.mp = 10
	var dry: Dictionary = await observe(target, 3.0)
	metrics["auto_toggle_on_mp_10"] = dry
	check(int(dry.casts) == 0 and int(dry.mp_spent) == 0 and int(dry.normal_log_lines) > 0, "MP 10 < 15: no 트리플 애로우 and no MP spent, normal attacks continue (%d casts, %d normal)" % [int(dry.casts), int(dry.normal_log_lines)])
	target.queue_free()
	audit_other_repeat()

## 포우 슬레이어 (the other repeat toggle): 122992 has ApplyCastDelayToRepeatingSpell 1,
## so its CastDelay 2000 ms paces the repeat and the attacks between stay normal.
func audit_other_repeat() -> void:
	var foe: Dictionary = world.original_skills.catalog.record_for("lm_45d35daedfc527c9")
	if not check(not foe.is_empty(), "포우 슬레이어 record"): return
	var skill: Dictionary = world.original_skills.progression.repeat_skill(foe)
	var cadence: Dictionary = skill.get("source523_repeat_cadence", {})
	metrics["foe_slayer_cadence"] = cadence
	check(int(skill.get("hits", 0)) == 3 and int(skill.get("hp", 0)) == 5 and int(skill.get("mp", -1)) == 0, "포우 슬레이어 keeps 3 hits and HPCost 5")
	check(bool(cadence.get("apply_cast_delay", false)) and is_equal_approx(float(skill.get("cooldown", 0.0)), 2.0) and int(cadence.get("cast_delay_ms", 0)) == 2000, "포우 슬레이어 repeats every original CastDelay 2.0 s")
	check(bool(skill.get("source523_weapon_attack", false)) and str(skill.get("attack_type", "")) == "melee", "포우 슬레이어 hits are melee weapon attacks (no SpellDamageBase)")
	var foe_buff: Dictionary = skill.get("source523_cast_buff", {})
	metrics["foe_slayer_range_and_buff"] = {"range_cells":skill.get("range_cells"), "attack_range_cells":world._current_attack_range_cells(), "cast_buff":foe_buff}
	check(int(skill.get("range_cells", 0)) == world._current_attack_range_cells(), "포우 슬레이어 IsAttackRange uses the worn weapon's attack range")
	check(bool(foe_buff.get("active", false)) and int(foe_buff.get("buff_class_id", 0)) == 76538 and int(foe_buff.get("additional", 0)) == 35 and is_equal_approx(float(foe_buff.get("chance", 0.0)), 1.0) and int(foe_buff.get("attacks", 0)) == 4 and foe_buff.get("weapon_types", []) == [11],
		"포우 슬레이어 buff 76538: +35 (InvokeOption 15618, 100 %%, ChainSword) for 4 attacks (%s)" % str(foe_buff))
	var triple: Dictionary = world.original_skills.progression.repeat_skill(record)
	var own: Dictionary = triple.get("source523_repeat_cadence", {})
	metrics["triple_arrow_cadence"] = own
	check(not bool(own.get("apply_cast_delay", true)) and is_equal_approx(float(own.get("interval", 0.0)), 0.5) and int(own.get("cast_delay_ms", 0)) == 80 and is_equal_approx(float(own.get("recovery_percent", 0.0)), 30.0) and bool(own.get("ignore_weapon_speed", false)),
		"트리플 애로우 cadence: every attack, 0.5 s (사용자 확인), CastDelay 80, recovery 30 %, weapon speed ignored")

## Range (2026-12-11 "원본대로"): 120712 CastRange 10 cells ("10칸 내") on the
## normal-attack cell grid, and the ON buff's OverridePlanAttackRange 10 as
## the approach/target range while ON (a bow's WeaponType.AttackRange is 12).
func audit_range(target: TwilightMonster) -> void:
	var progression = world.original_skills.progression
	var skill: Dictionary = progression.repeat_skill(record)
	var cells_on: int = world._current_attack_range_cells()
	var buff: Dictionary = skill.get("source523_cast_buff", {})
	metrics["range"] = {"repeat_range_cells":skill.get("range_cells"), "attack_range_cells_on":cells_on, "attack_range_cells_off":metrics.get("attack_range_cells_toggle_off"), "cast_buff":buff}
	check(int(skill.get("range_cells", 0)) == 10, "트리플 애로우 range is CastRange 10 cells (%s)" % str(skill.get("range_cells")))
	check(cells_on == 10, "while ON the approach/target range is OverridePlanAttackRange 10 cells (%d)" % cells_on)
	# From the row itself, not the catalog bow's own 10 cells, and for a bow only.
	check(progression.plan_range_override() == 10, "with a catalog bow in hand (%d)" % progression.plan_range_override())
	var bow: Variant = world.equipped_items.weapon
	world.equipped_items.weapon = first_weapon("체인소드")
	check(not first_weapon("체인소드").is_empty() and progression.plan_range_override() == 0, "not with another weapon (%d)" % progression.plan_range_override())
	# Invoke 15618 is for WeaponGroup 203, the chain sword.
	var added: Array = []
	for weapon: Variant in [world.equipped_items.weapon, bow]:
		world.equipped_items.weapon = weapon
		progression.attack_buff = {"active":true, "range_damage":0, "additional":35, "chance":1.0, "weapon_types":[11], "attacks":4, "left":4}
		added.append(progression.consume_attack_buff("melee"))
	progression.attack_buff = {}
	metrics["range"]["foe_slayer_buff_added"] = added
	check(added == [35, 0], "포우 슬레이어's +35 comes with a catalog chain sword only (%s)" % [added])
	check(int(buff.get("buff_class_id", 0)) == 53011 and int(buff.get("spell_level", -1)) == 0 and not bool(buff.get("active", true)), "buff 53011 RangeDamage needs spell level >= 1; level 0 adds nothing (%s)" % str(buff))
	await settle()
	var home: Vector2 = target.global_position
	# One direction with a clear line of sight to both 10 and 11 cells.
	var placed: Dictionary = {}
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		placed.clear()
		# Walk out along the direction on the map's own cell grid.
		for step: int in range(1, 900):
			var candidate: Vector2 = world.player.global_position + direction.normalized() * step * 4.0
			target.global_position = candidate
			var cells: int = world._weapon_cell_distance(target)
			if cells > 11: break
			if cells in [10, 11] and not placed.has(cells) and world._has_line_of_sight_world(world.player.global_position, candidate): placed[cells] = candidate
		if placed.size() == 2: break
	metrics["range_placement"] = {"found":placed.size(), "player":str(world.player.global_position)}
	if not check(placed.has(11) and placed.has(10), "targets placed at 10 and 11 cells"):
		target.global_position = home
		return
	for frame: int in 40: await physics_frame
	world.mp = world._effective_max_mp()
	target.global_position = placed[11]
	var far_in_range: bool = world._target_in_current_weapon_range(target)
	var far_cast: bool = progression.try_repeat(target)
	target.global_position = placed[10]
	var near_cast: bool = progression.try_repeat(target)
	metrics["range"]["at_11_cells"] = {"in_range":far_in_range, "cast":far_cast}
	metrics["range"]["at_10_cells"] = {"cast":near_cast, "pending_range_cells":world.pending_attack.get("range_cells", -1)}
	check(not far_in_range and not far_cast, "11 cells: outside the ON range, no 트리플 애로우")
	check(near_cast and int(world.pending_attack.get("range_cells", -1)) == 10, "10 cells: 트리플 애로우 fires")
	await settle()
	target.global_position = home

## Auto off until the attack and the flights in the air have landed.
func settle() -> void:
	world.player.set_auto_enabled(false)
	for frame: int in 180:
		await physics_frame
		if world.pending_attack.is_empty() and world.combat_flights.flights.is_empty(): break

class ArrowDisplay extends Node:
	var equipped_ammo: String
	var inventory: Dictionary = {}
	var hud := {"character_state":{}}
	var record: Dictionary
	var calls := 0
	var allowed := true
	func _find_catalog_item_record(key: String) -> Dictionary:
		return record if key == equipped_ammo else {}
	func _try_publish_skill_material_hud() -> bool:
		calls += 1
		return allowed

class VolleyProbe extends Node:
	var player: Dictionary
	var releases: Array = []
	var available := true
	func notify_current_source_spell_event(row: Dictionary, stage: String, point: Vector2, facing: int) -> bool:
		releases.append([row.ID, stage, point, facing])
		return available

func audit_arrow_release() -> void:
	var service := TwilightOriginalSkillService.new()
	var host := VolleyProbe.new()
	host.player = {"original_source_preview":host}
	service.world = host
	var row := {"ID":120712, "EffectSpriteID":24553, "EffectSpriteActionNo":0}
	var skill := {"source523_repeated_attack":true, "execution_spell_id":120712}
	check(service.triple_arrow_release(skill,row), "linked Triple Arrow action")
	for change: Dictionary in [{"ID":350},{"EffectSpriteID":0},{"EffectSpriteActionNo":1},{"EffectExplosionSpriteID":1}]:
		check(not service.triple_arrow_release(skill,row.merged(change,true)), "different effect retains existing route")
	check(not service.triple_arrow_release({},row), "ordinary hit remains unchanged")
	var aim := Vector2(15,17)
	for direction in 8:
		var shot := skill.duplicate()
		var flight := {"position":Vector2.RIGHT.rotated(direction * PI / 4.0), "previous":Vector2.ZERO, "visual_step":service._triple_arrow_step}
		check(service._triple_arrow_step(flight,row,shot,aim) and not flight.has("visual_step") and shot.get("_triple_arrow_shown",false)
			and host.releases.back() == [120712, "effect", aim, direction], "one original shot in direction %d" % direction)
	var flights := TwilightCombatFlights.new()
	root.add_child(flights)
	var target := Node2D.new()
	root.add_child(target)
	var callbacks := [0]
	host.releases.clear()
	for index in 3:
		flights.launch(Vector2.ZERO,target,"ranged",func():callbacks[0]+=1,1000,index*.08,
			{"visual_step":service._triple_arrow_step.bind(row,skill.duplicate(),aim)})
	for delta: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT]:
		target.position = delta * 320.0 + Vector2(0,24)
		flights._physics_process(.08)
	flights._physics_process(.8)
	check(host.releases == [[120712,"effect",aim,0],[120712,"effect",aim,6],[120712,"effect",aim,4]], "delayed arrows use their own first travel, even when target moves")
	check(callbacks[0]==3 and not skill.has("_triple_arrow_shown"), "three callbacks, no shared hit marker")
	flights.launch(Vector2.ZERO,target,"ranged",func():callbacks[0]+=1,1000,0,
		{"visual_step":service._triple_arrow_step.bind(row,skill.duplicate(),aim),"obstruction":func(_a,_b):return false})
	flights._physics_process(.1)
	check(host.releases.size()==3 and callbacks[0]==3, "blocked first step has neither a burst nor a hit")
	host.available = false
	var missing := skill.duplicate()
	check(not service._triple_arrow_step({"position":Vector2.UP,"previous":Vector2.ZERO},row,missing,aim)
		and not missing.has("_triple_arrow_shown"), "a missing track keeps the old impact fallback")
	flights.free()
	target.free()
	host.free()

func audit_arrow_display() -> void:
	const AMMO = preload("res://scripts/shop/source523_ammo.gd")
	const REPEAT = preload("res://scripts/skills/progression_runtime523.gd")
	var display := ArrowDisplay.new()
	var spec: Dictionary = AMMO._items().get("337", {})
	var key: String = spec.get("name", "fixture")
	display.equipped_ammo = key
	display.inventory[key] = 7
	display.record = {"source_item_class_id":337, "name":key, "slot":"ammo", "source":"twilight-shop523-ammo", "source_bless_raw":1}
	display.hud.character_state = {"weapon_ammo":key, "equipped_ammo":key}
	var ranged := {"attack_type":"ranged", "hp":0}
	var payment := {"counted_debits":{key:3}}
	for bad: Dictionary in [{}, {"native_material_only":true}, {"counted_debits":{key:0}}, {"counted_debits":{key:3,"other":1}}, {"counted_debits":{"other":3}}]:
		check(not REPEAT._publish_counted_arrows(display,ranged,bad), "only a single ordinary arrow debit can use partial publication")
	for skill: Dictionary in [{"attack_type":"melee"}, {"attack_type":"ranged","hp":1}]:
		check(not REPEAT._publish_counted_arrows(display,skill,payment), "other skills keep full publish")
	for field: String in ["equipped_ammo","weapon_ammo"]:
		display.hud.character_state[field] = "other"
		check(not REPEAT._publish_counted_arrows(display,ranged,payment), "a changed ammo binding rebuilds the HUD")
		display.hud.character_state[field] = key
	display.inventory[key] = 0
	check(not REPEAT._publish_counted_arrows(display,ranged,payment), "last arrow rebuilds the HUD")
	display.inventory[key] = 7
	display.record.source = "other"
	check(not REPEAT._publish_counted_arrows(display,ranged,payment) and display.calls == 0, "same-name foreign arrows excluded")
	display.record.source = "twilight-shop523-ammo"
	if spec.is_empty():
		check(not REPEAT._publish_counted_arrows(display,ranged,payment), "missing source does not allow the shortcut")
	else:
		check(REPEAT._publish_counted_arrows(display,ranged,payment) and display.calls == 1, "verified worn stack reuses material HUD once")
		display.allowed = false
		check(not REPEAT._publish_counted_arrows(display,ranged,payment) and display.calls == 2, "live stat/weight guard can veto publication")
	display.free()

func run() -> void:
	snapshot_user("user://")
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
	audit_arrow_release()
	audit_arrow_display()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "요정"), "actual Main entry")
	preload("res://tests/weightless_bag.gd").apply(world)
	await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	if world.get("field_population") != null: world.field_population.set_process(false)
	# The character enters in a safe village: fight on combat ground outside it.
	preload("res://tests/active_source_test_positions.gd").leave_village(world, [Vector2(120,0)])
	# Outside the village AI users may fight the player (ai_users.pvp_allowed);
	# one killed the character mid-measurement on a loaded runner (hp 0, the
	# death penalty popup, no casts). Turn them off with the game's own setting
	# (user:// is restored at the end), as the field population is above.
	world.ai_users.set_enabled(false)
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
