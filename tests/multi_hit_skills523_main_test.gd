extends SceneTree
## 523 multi-hit player skills on actual Main (2026-12-10 "다중타격 스킬들 제대로
## 동작하고 있니? 트리플 애로우, 제노사이드, 레퀴엠, 더블 샷 등등").
##   godot --headless --path <repo> --script res://tests/multi_hit_skills523_main_test.gd [-- --source523-pack=<root>]
## Original basis: SpellBonus → Bonus → BonusType "SpellAttackMultiple" of the
## spell that deals the damage (reached through ToggleOnSpellClassID /
## ChangeSpecialSpellClassID, BuffClassID → BuffBonus RepeatingSpellBehavior,
## NextSpellClassID, InvokeOption Attack_Spell, SpellClassIDByUserSettingMode).
## Without SpellAttackMultiple a spell hits once.
## Pack-free part: an approximated child spell with N original hits deals N
## separate hits (one number each), stops when the target dies, and leaves no
## nodes behind. Pack part: every runtime damage chain and both reviewed
## repeat toggles carry exactly the original SpellAttackMultiple; 트리플 애로우
## is released on Main and lands one hit per original hit; a target that dies
## mid-sequence takes no further hits; 제노사이드 / 제노사이드(레퀴엠) stay one hit;
## 더블 샷 rows are not a learnable 523 player spell. 제노사이드 with 제노사이드
## (레퀴엠) learned (user confirmation 2026-12-10): 3 hits per bundle spread over
## 1/2/3/5 NPC targets, the 10 % "더블 슬래시" (92953 SpellSplashMultiple) bundle,
## a dying target handing its hits on, AI users outside the NPC-only bundle.
## Without the pack only the first part runs (PRESENCE.partial). user:// is restored.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PACK := preload("res://scripts/boot/source523_pack.gd")
const HOST := preload("res://scripts/maps/current523_host.gd")
const SPELLS := preload("res://scripts/resources/current523_spell_data.gd")
const SOURCE_ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
## Reviewed toggles whose ON buff repeats an effect spell (RepeatingSpellBehavior).
const REPEAT := {"lm_b9f1605d690c64f7":120712, "lm_45d35daedfc527c9":122992}
## Every SpellAttackMultiple > 1 reached from a bound 523 player skill, with its count.
const SOURCE_MULTI := {120712:3, 122992:3, 77761:3, 64163:3, 123142:4, 123412:4, 87338:2, 101811:4, 101801:4, 107273:2, 107403:3}
## 제노사이드 / 제노사이드(레퀴엠) (효과): no SpellAttackMultiple (one hit per target).
const SINGLE := {"lmref_e3a5b72d38720e91":62624, "lmref_bd6c944f9db2b192":92953}
## Original maximum targets: SkillClass EffectDescID text pattern "n인" and,
## where present, the damage row's SpellClass.TargetLimitCount (0 = text only).
const TARGET_COUNTS := {"lmref_e3a5b72d38720e91":[5, 0], "lmref_e4a1c71950a0e431":[2, 0], "lmref_13a1f761c20f0db1":[3, 99011],
	"lmref_208ee185093e84c2":[10, 0], "lmref_bdc88fea2b571fee":[17, 122622], "lmref_7960b239328179c9":[4, 0], "lmref_8a3b534218ff7cbf":[3, 95742]}
## [거너] 더블 샷 rows: SpellAttackMultiple 2, but no SpellLearnLimit row.
const NOT_PLAYER := [18134, 17714]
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
		printerr("MULTI_HIT_SKILLS523_FAIL ", note)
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

## The original hit count of one SpellClass (1 when it declares none).
static func source_hits(spell_id: int) -> int:
	var hits: int = 1
	for entry: Dictionary in SPELLS.describe(spell_id).get("bonuses", []):
		if str(entry.get("type", {}).get("Name", "")) != "SpellAttackMultiple": continue
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or int(entry.bonus.get("BonusApplicationTypeID", 0)) != 0: continue
		hits = int(entry.bonus.Value)
	return hits

func spawn(hp: int, offset: Vector2 = Vector2(60, 0)) -> TwilightMonster:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"Multi-hit target","hp":hp,"ac":0}, world.player, world, null)
	target.hp = hp
	target.set_physics_process(false)
	target.global_position = world.player.global_position + offset
	return target

## Damage-number records of the shared bounded combat number owner since `serial`.
func numbers_since(serial: int) -> Array:
	return world.combat_vfx.active.filter(func(entry: Dictionary) -> bool:
		return str(entry.get("kind", "")) == "number" and int(entry.get("serial", -1)) >= serial and str(entry.get("text", "")) != "MISS")

func nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

## Live one-shot critical effects (original Critical / weapon critical). With the
## original art a critical spawns one per hit (5 nodes for the shared Critical)
## and frees it when it has played: a random critical is not a stacked node.
func critical_overlays() -> Array:
	return world.player.original_source_preview._overlay_nodes.filter(func(overlay: Variant) -> bool:
		return is_instance_valid(overlay) and not overlay.is_queued_for_deletion() and overlay._reference_overlay_parent.get("consumer") in ["weapon_critical","combat_result"])

func tree_size(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children(true): count += tree_size(child)
	return count

## One 4-hit cast: the nodes it added besides its critical effects, those
## effects, and the criticals it struck.
func cast_nodes(owner: String, target: TwilightMonster) -> Dictionary:
	var before_overlays: Array = critical_overlays()
	var criticals: int = world.critical_effect_count
	var before: int = nodes()
	world.original_skills.approx_cast_child(owner, {"effect":"damage","base":40,"number":2,"sides":6,"attack_type":"magic","hits":4}, target)
	var total: int = nodes()
	var spawned: Array = critical_overlays().filter(func(overlay: Node) -> bool: return overlay not in before_overlays)
	var overlay_nodes: int = 0
	for overlay: Node in spawned: overlay_nodes += tree_size(overlay)
	return {"before":before, "total":total, "own":total - before - overlay_nodes, "overlays":spawned.size(), "overlay_nodes":overlay_nodes,
		"criticals":world.critical_effect_count - criticals}

## A critical is rare (about 1.5 % a hit), so the first cast seldom shows one:
## cast until one is struck and hold it to the same node budget.
func audit_critical_nodes(target: TwilightMonster) -> void:
	var cast: Dictionary = {}
	var casts: int = 0
	while casts < 1000 and int(cast.get("criticals", 0)) == 0:
		cast = cast_nodes("multi_hit_critical", target)
		casts += 1
		if int(cast.own) > 0: break
	check(int(cast.criticals) > 0, "a critical is struck within 1000 casts (%d)" % casts)
	check(int(cast.own) <= 0, "4 hits with a critical add no nodes besides its effect (%d)" % int(cast.own))
	check(int(cast.overlays) <= int(cast.criticals), "a critical spawns at most one effect: %s" % str(cast))
	var deadline: int = Time.get_ticks_msec() + 10000
	while not critical_overlays().is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	check(critical_overlays().is_empty(), "every critical effect is freed after it played (%d left)" % critical_overlays().size())
	metrics["critical_cast"] = cast.merged({"casts":casts})

## Pack-free: the approximated child path deals one hit per original hit.
func audit_child_hits() -> void:
	var service = world.original_skills
	var owner: String = "multi_hit_probe"
	var target: TwilightMonster = spawn(1000000000)
	# Warm-up: the first hit after entry creates the shared, reused effect
	# pools once; the per-hit node budget is measured after it.
	service.approx_cast_child("multi_hit_warmup", {"effect":"damage","base":1,"number":0,"sides":1,"attack_type":"magic"}, target)
	await process_frame
	var before_hits: int = target.damage_hit_count
	var serial: int = world.combat_vfx.emitted
	var memory_before: int = OS.get_static_memory_usage()
	var cast: Dictionary = cast_nodes(owner, target)
	check(target.damage_hit_count - before_hits == 4, "4 original hits land 4 separate hits, got %d" % (target.damage_hit_count - before_hits))
	check(int(service.event_counts.get("approx_spell:" + owner, 0)) == 4, "each hit is its own damage event")
	check(numbers_since(serial).size() == 4, "one damage number per hit, got %d" % numbers_since(serial).size())
	before_hits = target.damage_hit_count
	service.approx_cast_child(owner, {"effect":"damage","base":40,"number":0,"sides":1,"attack_type":"magic"}, target)
	check(target.damage_hit_count - before_hits == 1, "a child without original hits stays one hit")
	var doomed: TwilightMonster = spawn(1, Vector2(70, 10))
	service.approx_cast_child(owner, {"effect":"damage","base":40,"number":0,"sides":1,"attack_type":"magic","hits":4}, doomed)
	check(doomed.dead and doomed.damage_hit_count == 1, "a target that dies on hit 1 takes no further hits (%d)" % doomed.damage_hit_count)
	for i: int in 90: await process_frame
	var nodes_after: int = nodes()
	metrics["child_cast"] = {"hits":4, "nodes_before":cast.before, "nodes_during_cast":cast.total, "critical_effect_nodes":cast.overlay_nodes, "nodes_after_90_frames":nodes_after,
		"static_memory_delta_bytes":OS.get_static_memory_usage() - memory_before, "number_records_active":world.combat_vfx.active.size(),
		"number_record_capacity":world.combat_vfx.CAPACITY}
	check(int(cast.own) <= 0, "4 hits add no nodes (%d)" % int(cast.own))
	check(int(cast.overlays) <= int(cast.criticals), "only a critical spawns its one-shot effect: %s" % str(cast))
	await audit_critical_nodes(target)
	check(world.combat_vfx.active.size() <= world.combat_vfx.CAPACITY, "damage numbers stay inside the bounded record pool")
	target.queue_free()
	if is_instance_valid(doomed): doomed.queue_free()

func chain_nodes(child: Variant, out: Array) -> void:
	var guard: int = 0
	while child is Dictionary and not (child as Dictionary).is_empty() and guard < 16:
		out.append(child)
		child = (child as Dictionary).get("next", {})
		guard += 1

## Pack: every runtime damage chain node carries its original hit count.
func audit_runtime_chains() -> void:
	var catalog = world.original_skills.catalog
	var nodes_seen: int = 0
	var multi: Dictionary = {}
	for record: Dictionary in catalog.records:
		var resolved: Dictionary = catalog.resolve(record)
		var found: Array = []
		for key: String in ["approx_child", "approx_self_child", "approx_tail523"]:
			chain_nodes(resolved.get(key, {}), found)
		var spec: Variant = resolved.get("source_approx523", {})
		if spec is Dictionary:
			for invoke: Variant in spec.get("invokes", []):
				if invoke is Dictionary: chain_nodes(invoke.get("spell", {}), found)
			for transform: Variant in spec.get("transforms", []):
				if transform is Dictionary: chain_nodes(transform.get("child", {}), found)
		for node: Dictionary in found:
			if str(node.get("effect", "")) != "damage": continue
			nodes_seen += 1
			var spell_id: int = int(node.get("spell_id", -1))
			var expected: int = source_hits(spell_id)
			check(int(node.get("hits", 1)) == expected, "%s damage spell %d carries original SpellAttackMultiple %d, got %d" % [str(record.id), spell_id, expected, int(node.get("hits", 1))])
			if expected > 1: multi["%s:%d" % [str(record.id), spell_id]] = expected
	metrics["runtime_damage_nodes"] = nodes_seen
	metrics["runtime_multi_hit_nodes"] = multi
	check(nodes_seen > 0, "runtime damage chains were read")

func release_repeat(skill: Dictionary, target: TwilightMonster, move_away: bool = false) -> Dictionary:
	var resolved_before: int = world.combat_flights.resolved_count
	var hits_before: int = target.damage_hit_count
	var serial: int = world.combat_vfx.emitted
	var events_before: int = int(world.original_skills.event_counts.get(str(skill.id), 0))
	var action: Dictionary = {"kind":str(skill.attack_type) if str(skill.attack_type) in ["ranged", "magic"] else "melee",
		"generation":world.combat_generation, "target":weakref(target), "target_life_id":target.life_id,
		"original_skill":skill, "original_target_life_id":target.life_id}
	for frame: int in 120: await process_frame
	var idle_start: int = nodes()
	for frame: int in 180: await process_frame
	var idle_drift: int = nodes() - idle_start
	var nodes_before: int = nodes()
	var memory_before: int = OS.get_static_memory_usage()
	var started: int = Time.get_ticks_usec()
	world.original_skills.launch_at_marker(action, target)
	var times: Array = []
	var peak: int = nodes()
	var last_hits: int = target.damage_hit_count
	for frame: int in 240:
		await physics_frame
		if move_away and frame == 0: target.global_position = world.player.global_position + Vector2(900, 0)
		peak = maxi(peak, nodes())
		if is_instance_valid(target) and target.damage_hit_count != last_hits:
			for i: int in target.damage_hit_count - last_hits: times.append(snappedf((Time.get_ticks_usec() - started) / 1000000.0, 0.001))
			last_hits = target.damage_hit_count
		if world.combat_flights.flights.is_empty() and frame > 2: break
	var landed: int = target.damage_hit_count - hits_before if is_instance_valid(target) else last_hits - hits_before
	var numbers: int = numbers_since(serial).size()
	# Let the hit effects and numbers play out before counting nodes again.
	for frame: int in 180:
		await process_frame
		peak = maxi(peak, nodes())
	return {"flights":world.combat_flights.resolved_count - resolved_before, "hits":landed,
		"numbers":numbers, "events":int(world.original_skills.event_counts.get(str(skill.id), 0)) - events_before,
		"hit_times_s":times, "idle_drift_180_frames":idle_drift, "nodes_before":nodes_before, "nodes_peak":peak, "nodes_after":nodes(),
		"static_memory_delta_bytes":OS.get_static_memory_usage() - memory_before}

## Pack: reviewed repeat toggles (트리플 애로우, 포우 슬레이어) on actual Main.
func audit_repeat() -> void:
	var service = world.original_skills
	for id: String in REPEAT:
		var record: Dictionary = service.catalog.record_for(id)
		if not check(not record.is_empty(), "bound repeat skill " + id): continue
		var skill: Dictionary = service.progression.repeat_skill(record)
		var expected: int = source_hits(int(REPEAT[id]))
		check(expected == int(SOURCE_MULTI[REPEAT[id]]), "%s effect %d original SpellAttackMultiple %d" % [id, int(REPEAT[id]), expected])
		if not check(not skill.is_empty() and int(skill.get("hits", 0)) == expected and int(skill.get("execution_spell_id", 0)) == int(REPEAT[id]),
			"%s repeats its original effect %d with %d hits" % [id, int(REPEAT[id]), expected]): continue
		if id != "lm_b9f1605d690c64f7": continue
		# 트리플 애로우: released on Main, one landed flight and one result per hit.
		var target: TwilightMonster = spawn(1000000000)
		var shot: Dictionary = await release_repeat(skill, target)
		metrics["triple_arrow_cast"] = shot
		check(int(shot.flights) == expected, "트리플 애로우 resolves %d flights, got %d" % [expected, int(shot.flights)])
		check(int(shot.hits) == int(shot.events) and int(shot.numbers) == int(shot.hits), "each landed hit is its own damage roll with one number (%d/%d/%d)" % [int(shot.hits), int(shot.events), int(shot.numbers)])
		check(int(shot.hits) >= 1 and int(shot.hits) <= expected, "트리플 애로우 lands at most its original hits")
		check(int(shot.nodes_after) - int(shot.nodes_before) <= maxi(0, int(shot.idle_drift_180_frames)) + 4, "a full 트리플 애로우 leaves no nodes behind once its effects end (%d -> %d, idle drift %d)" % [int(shot.nodes_before), int(shot.nodes_after), int(shot.idle_drift_180_frames)])
		check(int(shot.nodes_peak) - int(shot.nodes_before) <= 64, "a 트리플 애로우 cast stays inside a small node budget (peak +%d)" % (int(shot.nodes_peak) - int(shot.nodes_before)))
		target.queue_free()
		var doomed: TwilightMonster = spawn(1, Vector2(60, 8))
		var dying: Dictionary = await release_repeat(skill, doomed)
		metrics["triple_arrow_target_dies"] = dying
		check(int(dying.hits) == 1 and int(dying.flights) <= expected and (not is_instance_valid(doomed) or doomed.dead), "a target dead on hit 1 takes no further 트리플 애로우 hits (%d hits, %d flights)" % [int(dying.hits), int(dying.flights)])
		if is_instance_valid(doomed): doomed.queue_free()
		# Leaving range mid-sequence: flights already in the air keep homing (TWILIGHT; the original timing is not in the rows).
		var runner: TwilightMonster = spawn(1000000000)
		var moved: Dictionary = await release_repeat(skill, runner, true)
		metrics["triple_arrow_target_left_range"] = moved
		check(int(moved.hits) <= expected and int(moved.numbers) == int(moved.hits), "a target leaving range takes no extra or unnumbered hits (%d)" % int(moved.hits))
		runner.queue_free()

## Pack: owned SpellTransformID rows change the cast effect and its hit count;
## SpellSplashMultiple is 제노사이드(레퀴엠)'s "더블 슬래시" chance.
func audit_transforms() -> void:
	var source523 = world.original_skills.catalog.source523
	var owns := func(ids: Array) -> Callable: return func(id: String) -> bool: return ids.has(id)
	var none: Callable = owns.call([])
	var impact: String = "lmref_4460f363814d0aef"
	var halphas: String = "lmref_42430b8b7121347d"
	check(source523.transformed_effect(122992, none) == 122992, "포우 슬레이어 keeps its effect without upgrades")
	check(source523.transformed_effect(122992, owns.call([impact])) == 64163, "포우 슬레이어(임팩트) replaces 122992 with 64163")
	var with_halphas: int = source523.transformed_effect(122992, owns.call([impact, halphas]))
	check(with_halphas == 123142 and source523.source_attack_multiple(with_halphas) == 4, "할파스 makes 포우 슬레이어 4 hits (%d)" % with_halphas)
	var giga: int = source523.transformed_effect(107273, owns.call(["lmref_1e59dae8f1623c13"]))
	check(giga == 107403 and source523.source_attack_multiple(giga) == 3, "기가 드라이브 makes 썬더 플릭 3 hits")
	var spirit: int = source523.transformed_effect(120712, owns.call(["lmref_4d17b5daa22943f6"]))
	check(spirit == 77761 and source523.source_attack_multiple(spirit) == 3, "트리플 애로우(스피릿) keeps 3 hits")
	check(source523.source_splash_multiple(62624).is_empty(), "plain 제노사이드 has no SpellSplashMultiple")
	var requiem: int = source523.transformed_effect(62624, owns.call(["lmref_bd6c944f9db2b192"]))
	var splash: Dictionary = source523.source_splash_multiple(requiem)
	check(requiem == 92953 and int(splash.get("count", 0)) == 2 and is_equal_approx(float(splash.get("chance", 0)), 0.1),
		"제노사이드(레퀴엠) casts 92953: 10%% chance of 2 attacks (%s)" % str(splash))
	metrics["requiem_splash"] = splash
	var service = world.original_skills
	check(service.source_reference_hits({"id":"lmref_60123ce76d64b94a", "hits":1}) == 2, "썬더 플릭 deals its original 2 hits")
	check(service.source_reference_hits({"id":"lmref_ed5b82212a7ef89b", "hits":4}) == 4, "나이트메어 deals its original 4 hits")
	check(service.source_reference_hits({"id":"lmref_e3a5b72d38720e91"}) == 1, "제노사이드 stays one hit per target")
	# The splash roll on a live target: with the chance forced, 2 hits land.
	var target: TwilightMonster = spawn(1000000000, Vector2(50, -6))
	var before: int = target.damage_hit_count
	var rolls: int = 400
	var doubled: int = 0
	for i: int in rolls:
		var count: int = target.damage_hit_count
		world.original_skills._reference_hit_series({"id":"multi_hit_splash_probe","name":"probe","power":10,"attack_type":"melee","shape":"single"}, target)
		doubled += int(target.damage_hit_count - count > 1)
	check(doubled == 0 and target.damage_hit_count - before == rolls, "a reference skill without splash evidence lands one hit per roll")
	target.queue_free()

## Distribution of one 제노사이드(레퀴엠) bundle set over `count` NPC targets.
func requiem_cast(count: int, hp: int = 1000000000) -> Dictionary:
	var service = world.original_skills
	var skill: Dictionary = service.catalog.resolve(service.catalog.record_for(service.GENOCIDE_SKILL))
	var spawned: Array = []
	for i: int in count: spawned.append(spawn(hp, Vector2(40 + 6 * i, 6 * (i % 2))))
	var serial: int = world.combat_vfx.emitted
	var nodes_before: int = nodes()
	var memory_before: int = OS.get_static_memory_usage()
	service.impact(skill, spawned[0], spawned[0].life_id, world.player.global_position.direction_to(spawned[0].global_position), true, false, spawned[0])
	var per: Array = []
	for target: TwilightMonster in spawned:
		per.append(service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[0]) == target.get_instance_id()).size())
	var landed: int = service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[1]) >= 0).size()
	var damages: Array = service.requiem_last_strikes.map(func(strike: Array) -> int: return int(strike[1]))
	var result: Dictionary = {"targets":count, "per_target":per, "bundles":service.requiem_last_bundles, "landed":landed,
		"numbers":numbers_since(serial).size(), "damages":damages, "nodes_before":nodes_before, "nodes_after":nodes(),
		"static_memory_delta_bytes":OS.get_static_memory_usage() - memory_before}
	for target: TwilightMonster in spawned: if is_instance_valid(target): target.queue_free()
	await process_frame
	return result

## Pack: 제노사이드 with 제노사이드(레퀴엠) learned (user confirmation 2026-12-10):
## 3 hits per bundle spread over the NPC targets, 10 % "더블 슬래시" bundle.
func audit_requiem() -> void:
	var service = world.original_skills
	var splash: Dictionary = world.original_skills.catalog.source523.source_splash_multiple(92953)
	metrics["requiem_splash"] = splash
	check(int(splash.get("count", 0)) == 2 and is_equal_approx(float(splash.get("chance", 0)), 0.1), "92953 SpellSplashMultiple: 10%% chance, 2 bundles (%s)" % str(splash))
	check(source_hits(62624) == 1 and source_hits(92953) == 1, "제노사이드 rows declare no SpellAttackMultiple")
	if not check(QA.enter_game(world, "사신"), "class change to 사신 on actual Main"): return
	await process_frame
	world.level = 90
	var catalog = service.catalog
	for id: String in [service.GENOCIDE_SKILL, service.REQUIEM_SKILL]: catalog.learned[id] = 1
	catalog.revision += 1
	var genocide: Dictionary = catalog.record_for(service.GENOCIDE_SKILL)
	var resolved: Dictionary = catalog.resolve(genocide)
	if not check(service.requiem_genocide_active(resolved), "제노사이드(레퀴엠) is owned and active (%s)" % str(catalog.source_learning_status(catalog.record_for(service.REQUIEM_SKILL)))): return
	check(not resolved.has("reference_extra_hit_chance") and not resolved.has("reference_focus_damage"), "the TWILIGHT 27%/18% approximation is gone")
	var expected: Dictionary = {1:[3], 2:[2, 1], 3:[1, 1, 1], 5:[1, 1, 1, 0, 0]}
	for count: int in [1, 2, 3, 5]:
		world.rng.seed = 7
		var trial: Dictionary = {}
		# A seed whose double-slash roll misses, for the single-bundle layout.
		for seed_value: int in range(7, 400):
			var probe := RandomNumberGenerator.new()
			probe.seed = seed_value
			if probe.randf() >= 0.1:
				world.rng.seed = seed_value
				break
		trial = await requiem_cast(count)
		metrics["requiem_%d_targets" % count] = trial
		check(int(trial.bundles) == 1 and trial.per_target == expected[count], "%d target(s): hits %s, expected %s" % [count, str(trial.per_target), str(expected[count])])
		check(int(trial.numbers) == int(trial.landed), "%d target(s): one damage number per landed hit (%d/%d)" % [count, int(trial.numbers), int(trial.landed)])
		check(int(trial.nodes_after) <= int(trial.nodes_before) + count, "%d target(s): no per-hit nodes (%d -> %d)" % [count, int(trial.nodes_before), int(trial.nodes_after)])
	# 더블 슬래시: a seed whose first roll is under 10 % fires the bundle twice.
	for seed_value: int in range(1, 2000):
		var probe := RandomNumberGenerator.new()
		probe.seed = seed_value
		if probe.randf() < 0.1:
			world.rng.seed = seed_value
			metrics["requiem_double_seed"] = seed_value
			break
	var doubled: Dictionary = await requiem_cast(2)
	metrics["requiem_double_slash"] = doubled
	check(int(doubled.bundles) == 2 and doubled.per_target == [4, 2], "더블 슬래시 fires the 3-hit bundle twice over 2 targets: %s" % str(doubled.per_target))
	# A target that dies passes its remaining hits to the living one.
	world.rng.seed = 11
	for seed_value: int in range(11, 400):
		var probe := RandomNumberGenerator.new()
		probe.seed = seed_value
		if probe.randf() >= 0.1:
			world.rng.seed = seed_value
			break
	var weak: TwilightMonster = spawn(1, Vector2(40, 0))
	var strong: TwilightMonster = spawn(1000000000, Vector2(46, 6))
	service.requiem_genocide_strikes(resolved, [weak, strong] as Array[TwilightMonster], true)
	var landed_weak: int = service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[0]) == weak.get_instance_id() and int(strike[1]) >= 0).size()
	var to_strong: int = service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[0]) == strong.get_instance_id()).size()
	metrics["requiem_target_dies"] = {"weak_landed":landed_weak, "strong_hits":to_strong, "strikes":service.requiem_last_strikes.size()}
	check(landed_weak <= 1 and service.requiem_last_strikes.size() == 3 and (not weak.dead or to_strong == 3 - service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[0]) == weak.get_instance_id()).size()),
		"a target that dies hands its remaining hits to the living one")
	var all_dead: TwilightMonster = spawn(1, Vector2(40, 0))
	for seed_value: int in range(11, 400):
		var probe := RandomNumberGenerator.new()
		probe.seed = seed_value
		if probe.randf() >= 0.1:
			world.rng.seed = seed_value
			break
	service.requiem_genocide_strikes(resolved, [all_dead] as Array[TwilightMonster], true)
	check(service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[1]) > 0).size() <= 1, "the bundle stops when no target is alive")
	for target: Variant in [weak, strong, all_dead]: if is_instance_valid(target): target.queue_free()
	# A player combatant (AI user) keeps the plain one-hit area ("NPC 한정").
	var npc: TwilightMonster = spawn(1000000000, Vector2(40, 0))
	var pc: TwilightMonster = spawn(1000000000, Vector2(46, 6))
	pc.set_meta("is_player_combatant", true)
	var pc_before: int = pc.damage_hit_count
	service.impact(resolved, npc, npc.life_id, world.player.global_position.direction_to(npc.global_position), true, false, npc)
	var pc_strikes: int = service.requiem_last_strikes.filter(func(strike: Array) -> bool: return int(strike[0]) == pc.get_instance_id()).size()
	metrics["requiem_pvp"] = {"pc_bundle_strikes":pc_strikes, "pc_hits":pc.damage_hit_count - pc_before}
	check(pc_strikes == 0 and pc.damage_hit_count - pc_before <= 1, "a player combatant is not part of the NPC-only bundle")
	npc.queue_free()
	pc.queue_free()

## Pack: maximum targets follow the original count, and Main's own target
## selection hits exactly that many when more monsters stand in range.
func audit_target_counts() -> void:
	var service = world.original_skills
	var counts: Dictionary = {}
	for id: String in TARGET_COUNTS:
		var expected: int = int(TARGET_COUNTS[id][0])
		var row: int = int(TARGET_COUNTS[id][1])
		if row > 0: check(int(SOURCE_ROWS.row("SpellClass", row).get("TargetLimitCount", -1)) == expected, "SpellClass %d TargetLimitCount %d" % [row, expected])
		var record: Dictionary = service.catalog.record_for(id)
		if not check(not record.is_empty(), "bound skill " + id): continue
		var resolved: Dictionary = service.catalog.resolve(record)
		if resolved.has("approx_child") or resolved.has("source_approx523_active") or not resolved.has("reference_approx523"):
			# The pack runs this skill through the single-target original child spell route.
			counts[id] = {"expected":expected, "route":"source_approx" if resolved.has("source_approx523_active") else str(resolved.get("mode")), "targets":resolved.get("targets")}
			continue
		check(int(resolved.get("targets", -1)) == expected, "%s targets %d, got %s" % [id, expected, str(resolved.get("targets"))])
		if id in ["lmref_e3a5b72d38720e91", "lmref_bdc88fea2b571fee"]:
			var spawned: Array = []
			for i: int in expected + 4: spawned.append(spawn(1000000000, Vector2(30 + (i % 5) * 7, -14 + (i / 5) * 7)))
			var hit: int = service.targets(resolved, spawned[0], world.player.global_position.direction_to(spawned[0].global_position)).size()
			counts[id] = {"expected":expected, "in_range":spawned.size(), "selected":hit}
			check(hit == expected, "%s selects %d of %d monsters in range, got %d" % [id, expected, spawned.size(), hit])
			for target: TwilightMonster in spawned: target.queue_free()
			await process_frame
	metrics["target_counts"] = counts

## Pack (follow-up): 디그니티 "더블 스탭" 2 hits (87338 SpellAttackMultiple 2;
## area 87368 → 87758 unconditional chain), 다크 소울 plate 3 ticks (88862
## SpellPlateInterval 1000 / Duration 2500), 데스 스턴(레퀴엠) 처형 63164.
func audit_followup_rows() -> void:
	var service = world.original_skills
	# Strikes on actual Main: tests/toggle_skills_original_main_test.gd.
	var stabs: Array = service.original_procs.data()["lmref_fb788df51db28781"].options
	check(int(stabs[0].waves[0].multiple) == 2 and service.catalog.source523.source_attack_multiple(int(stabs[0].waves[0].spell)) == 2 and stabs[1].waves.map(func(wave: Dictionary) -> int: return int(wave.spell)) == [87368, 87758], "디그니티 single/area land 2 hits per target")
	var dark_soul: Dictionary = service.catalog.record_for("lm_82baa209008667a5")
	if check(not dark_soul.is_empty(), "다크 소울 bound"):
		var spec: Dictionary = service.stackable.spec_for(dark_soul)
		metrics["dark_soul_plate"] = spec.get("effect", {})
		check(int(spec.get("effect", {}).get("hits", 0)) == 3 and int(spec.get("effect", {}).get("targets", 0)) == 5, "다크 소울 #3회 타격 plate: 3 ticks on up to 5 NPCs")

## Pack (follow-up, 사신): 데스 스턴(레퀴엠) stun 66264 casts 63164 when it ends.
func audit_execution() -> void:
	var service = world.original_skills
	var catalog = service.catalog
	var base_id: String = "lmref_0c9891499cb918c4"
	for id: String in [base_id, "lmref_f698a44dbdcb1737"]: catalog.learned[id] = 1
	catalog.revision += 1
	var transform: Dictionary = catalog.approx_transform_for(base_id)
	var nodes: Array = []
	chain_nodes(transform.get("child", {}), nodes)
	var rider: Dictionary = {}
	for node: Dictionary in nodes: if node.has("on_expire"): rider = node
	metrics["execution_transform"] = {"from":transform.get("from_spell"), "to":transform.get("to_spell"), "on_expire":rider.get("on_expire", {})}
	if not check(not rider.is_empty(), "데스 스턴(레퀴엠) stun carries its original 처형 spell (%s)" % str(transform.keys())): return
	var spec: Dictionary = rider.on_expire
	check(int(spec.spell_id) == 63164 and is_equal_approx(float(spec.lost_hp_percent), 0.15) and int(spec.min) == 500 and int(spec.max) == 1500 and is_equal_approx(float(spec.hit_chance), 0.55),
		"63164: 15%% of lost HP, 500..1500, 55%% hit (%s)" % str(spec))
	var target: TwilightMonster = spawn(1000000, Vector2(40, 0))
	target.hp = 1000000 - 5000
	var queued: bool = false
	for attempt: int in 40:
		for node: Dictionary in nodes: service.approx_cast_child(base_id, node, target)
		if not service.expire_spells.is_empty(): queued = true; break
	if not check(queued and target.is_stunned(), "the stun lands and waits for its end"): target.queue_free(); return
	var nodes_before: int = nodes()
	await process_frame
	check(service.expire_spells.size() == 1, "one bounded record while the stun lasts")
	for seed_value: int in range(1, 400):
		var probe := RandomNumberGenerator.new()
		probe.seed = seed_value
		if probe.randf() < 0.55:
			world.rng.seed = seed_value
			break
	var lost: int = target.max_hp - target.hp
	var expected: int = clampi(int(lost * 0.15), 500, 1500)
	target.stun_remaining = 0.0
	service._tick_expire_spells()
	metrics["execution"] = {"lost_hp":lost, "expected":expected, "fired":service.last_expire_spell, "pending_after":service.expire_spells.size(), "nodes_delta":nodes() - nodes_before}
	check(bool(service.last_expire_spell.get("hit", false)) and int(service.last_expire_spell.get("amount", 0)) == expected and service.expire_spells.is_empty(),
		"처형 fires once when the stun ends: %s, expected %d" % [str(service.last_expire_spell), expected])
	target.queue_free()

## Original PC-only areas applied to monsters (user decision B, 2026-12-10,
## the 2026-11-16 pvp_only_to_npc policy): [expected monsters, row evidence].
const PC_AREA := {"lmref_e4a1c71950a0e431":[3, "99741 TargetLimitCount 2 → 55314 TK 244, IncludeTargettingTarget=false: the target and 2 others"],
	"lmref_8a3b534218ff7cbf":[3, "95742 TargetLimitCount 3, TK 244"],
	"lmref_7960b239328179c9":[4, "107843 TargetLimitCount 4, TK 352"],
	"lmref_13a1f761c20f0db1":[3, "99011 TargetLimitCount 3, TK 352"],
	"lmref_118e8fcbce796ace":[4, "87478 TargetLimitCount 3, TK 352, IncludeTargettingTarget=false: the target and 3 others"],
	"lmref_3165fd34e9bcac3a":[4, "73102 SampleTargetMaxCount 4 (TargetLimitCount 5), TK 352"],
	"lmref_b864ab63b5fc91ed":[-1, "87228 TK 244 radius 6, no TargetLimitCount/damage row (SpellNode 미해석)"]}
var pc_area_strict: bool = true

func _affected(target: TwilightMonster, hits_before: int) -> Dictionary:
	if not is_instance_valid(target): return {"hits":0, "status":false}
	var status_on: bool = target.is_stunned() or target.fear_remaining > 0.0 or target.hold_remaining > 0.0 \
		or world.original_skills.status.debuffs.has(target.get_instance_id())
	return {"hits":target.damage_hit_count - hits_before, "status":status_on}

func _chain_summary(child: Dictionary) -> Array:
	var out: Array = []
	var cursor: Dictionary = child
	while not cursor.is_empty() and out.size() < 16:
		out.append("%d:%s%s" % [int(cursor.get("spell_id",0)), str(cursor.get("effect","")), "*" if cursor.has("pc_area") else ""])
		cursor = cursor.get("next", {})
	return out

## One cast of each skill over 8 monsters around a primary target on actual
## Main: monsters selected, monsters affected, hits per monster.
func audit_pc_area() -> void:
	var service = world.original_skills
	var table: Dictionary = {}
	for id: String in PC_AREA:
		var record: Dictionary = service.catalog.record_for(id)
		if not check(not record.is_empty(), "bound " + id): continue
		var resolved: Dictionary = service.catalog.resolve(record).duplicate(true)
		resolved["accuracy"] = 100000
		resolved["status_chance"] = 1.0
		var spawned: Array = []
		for i: int in 8: spawned.append(spawn(1000000000, Vector2(36 + (i % 4) * 8, -8 + (i / 4) * 12)))
		var primary: TwilightMonster = spawned[0]
		var before: Array = spawned.map(func(t: TwilightMonster) -> int: return t.damage_hit_count)
		var selected: int = service.targets(resolved, primary, world.player.global_position.direction_to(primary.global_position)).size()
		var nodes_before: int = nodes()
		var memory_before: int = OS.get_static_memory_usage()
		world.rng.seed = 5
		var mode: String = str(resolved.get("mode", ""))
		if mode in ["attack", "status"]:
			service.impact(resolved, primary, primary.life_id, world.player.global_position.direction_to(primary.global_position), str(resolved.get("shape","single")) != "single", false, primary)
		elif resolved.has("approx_pc_area_after_buff"):
			service.approx_pc_area_after_buff(resolved)
		# 룬 스트라이크 95752: its area follows after NextSpellDelay 1200 ms.
		world.hp = maxi(1, world.hp)
		service._tick_waiting_chains(2.0)
		await process_frame
		var affected: int = 0
		var hits: Array = []
		for i: int in spawned.size():
			var a: Dictionary = _affected(spawned[i], before[i])
			if int(a.hits) > 0 or bool(a.status): affected += 1
			hits.append(int(a.hits))
		if resolved.get("approx_pc_area_after_buff", {}).has("parts"):
			# 뱅가드: 99871 beside 99011 slows everyone near and a strike can miss,
			# so the count of 99011 is that of the monsters it chose.
			var chosen: Array = service.AREA_BUNDLE.victims(service, resolved.approx_pc_area_after_buff.parts[0])
			affected = chosen.size()
			check(range(spawned.size()).all(func(i: int) -> bool: return (int(hits[i]) == 0 and not service.status.has_source_debuff(spawned[i], 80951)) or spawned[i] in chosen), "%s strikes none but those: %s" % [id, hits])
		table[id] = {"name":str(record.get("name","")), "mode":mode, "shape":str(resolved.get("shape","")), "targets":resolved.get("targets"),
			"route":"source_approx" if resolved.has("source_approx523_active") else ("approx_child" if resolved.has("approx_child") else "reference"),
			"selected":selected, "affected":affected, "hits_per_monster":hits, "expected":int(PC_AREA[id][0]), "rows":str(PC_AREA[id][1]),
			"chain":_chain_summary(resolved.get("source_approx523_active",{}).get("child",{})), "area_after_buff":resolved.has("approx_pc_area_after_buff"),
			"nodes_delta":nodes() - nodes_before, "static_memory_delta_bytes":OS.get_static_memory_usage() - memory_before}
		if pc_area_strict and int(PC_AREA[id][0]) > 0:
			check(affected == int(PC_AREA[id][0]), "%s affects %d of 8 monsters, got %d (%s)" % [id, int(PC_AREA[id][0]), affected, str(table[id])])
			# No SpellAttackMultiple in these rows: one hit per damage row. The
			# struck target also takes the root row's hit (룬 스트라이크 95742
			# includes it: root + area = 2), the others one.
			check(hits.max() <= 2 and hits.slice(1).max() <= 1, "%s: hits per monster %s" % [id, str(hits)])
		for t: Variant in spawned: if is_instance_valid(t): t.queue_free()
		service.status.clear()
		await process_frame
	metrics["pc_area"] = table

func audit_source_rows() -> void:
	for spell_id: int in SOURCE_MULTI:
		check(source_hits(spell_id) == int(SOURCE_MULTI[spell_id]), "SpellClass %d SpellAttackMultiple %d" % [spell_id, int(SOURCE_MULTI[spell_id])])
	var catalog = world.original_skills.catalog
	for id: String in SINGLE:
		check(source_hits(int(SINGLE[id])) == 1, "SpellClass %d declares no SpellAttackMultiple" % int(SINGLE[id]))
		var record: Dictionary = catalog.record_for(id)
		if check(not record.is_empty(), "bound skill " + id):
			check(int(catalog.resolve(record).get("hits", 1)) == 1, "%s stays one hit" % id)
	var bindings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")).skills
	for spell_id: int in NOT_PLAYER:
		check(source_hits(spell_id) == 2 and SPELLS.describe(spell_id).get("learn_limits", []).is_empty(), "SpellClass %d (더블 샷) has 2 hits and no SpellLearnLimit" % spell_id)
		for id: String in bindings: check(int(bindings[id].get("spell_id", -1)) != spell_id, "더블 샷 row %d is not bound to a player skill" % spell_id)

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
	# Only the test's own targets stand in range: field monsters are removed.
	for mob: Node in world.monsters_root.get_children(): mob.queue_free()
	await process_frame
	world.level = 90
	await audit_child_hits()
	var installed: bool = PRESENCE.definitions() and not world.original_skills.catalog.source523.profiles.is_empty()
	metrics["installed"] = installed
	if installed:
		audit_source_rows()
		audit_runtime_chains()
		audit_transforms()
		await audit_repeat()
		await audit_target_counts()
		await audit_pc_area()
		audit_followup_rows()
		await audit_requiem()
		await audit_execution()
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("MULTI_HIT_SKILLS523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "metrics":metrics}, installed, "original SpellAttackMultiple of the bound 523 skills on actual Main")))
	quit(0 if failures.is_empty() else 1)
