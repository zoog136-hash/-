extends SceneTree
## Entering a map admits the NPC kinds its active regions spawn while the map
## is configured (loading), so the first actor of a kind no longer pays the
## original NPC closure in a gameplay frame. Only admission happens there: the
## step follows the actor's own projection path and creates nothing.
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
var checks: int = 0
var failures: Array[String] = []

class CatalogStub extends RefCounted:
	func project_actor_record(record: Dictionary) -> Dictionary: return record

class SpellServiceStub extends RefCounted:
	var catalog := CatalogStub.new()

class WorldStub extends Node:
	var field_map: PlayableField
	var active_map_id: String = "scope_fixture"
	var patch523_npc_spells := SpellServiceStub.new()

class CountingPopulation extends FieldPopulation:
	var attempts: Array[String] = []

	func _patch523_resolved_admission(record: Dictionary) -> Dictionary:
		attempts.append(record.name)
		for _check: int in 3: POLICY.settings()
		return {"ok": false}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PREADMIT_MAP_KINDS_FAIL: ", label)

func _initialize() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/maps/field_population.gd")
	var configure_at: int = source.find("func configure(controller: Node, value: PlayableField) -> void:")
	var configure_end: int = source.find("\nfunc ", configure_at + 10)
	check(source.substr(configure_at, configure_end - configure_at).contains("_preadmit_active_kinds()"), "configure admits the active kinds")
	var at: int = source.find("func _preadmit_active_kinds(at: Vector2 = Vector2.INF, budget_usec: int = -1) -> Dictionary:")
	var body: String = source.substr(at, source.find("\nfunc ", at + 10) - at)
	var kind_at: int = source.find("func _kind_npc_record(name: String, map_id: String, host_map: String, stats: Dictionary) -> Dictionary:")
	var kind: String = source.substr(kind_at, source.find("\nfunc ", kind_at + 10) - kind_at)
	check(body.contains("if not _preadmit_region(region, at): continue") and source.contains("if not at.is_finite(): return _zone_active(region)"), "only regions that spawn on entry, or around a prepared jump destination")
	check(body.contains("_kind_npc_record(str(name_value), map_id, host_map, stats)") and kind.contains("_patch523_resolved_admission(base)") and kind.contains("SOURCE_M_PORT.apply(resolved.record, map_id)") and kind.contains("base508_monster_bindings.gd\").apply(record, host_map)") and body.contains("catalog.project_actor_record(base508.npc_record(int(bound.source_m_npc_id), bound))"), "the actor's own projection path")
	check(not (body + kind).contains("_spawn_slot") and not (body + kind).contains("rng") and not (body + kind).contains("slots.append") and not (body + kind).contains("remaining"), "no actor, slot, RNG or timer change")
	# Entered without a loading screen, the kinds are admitted over frames.
	var configure_body: String = source.substr(configure_at, configure_end - configure_at)
	check(configure_body.contains("if not is_inside_tree() or _loading_shown(): _preadmit_active_kinds()") and configure_body.contains("_preadmit_in_play = true"), "map entry in play defers the admission")
	check(body.contains("if budget_usec >= 0 and stats.projected > 0 and FRAME_HITCH.now() - started >= budget_usec:") and source.contains("_preadmit_active_kinds(Vector2.INF, PREADMIT_FRAME_USEC)") and source.contains("if _preadmit_in_play or not _boss_prewarm_queue.is_empty(): _entry_work_step()"), "deferred admission is spread over frames by a per-frame budget")
	check(source.contains("return tree.paused and (tree.get_first_node_in_group(\"twilight_loading\") != null or tree.get_first_node_in_group(\"twilight_dungeon_loading\") != null)"), "loading means a paused tree under the boot or transition overlay")
	check(body.contains("FRAME_HITCH.detail(\"spawn.preadmit_kinds\""), "recorded for the phone performance log")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var ready_at: int = world.find("func loading_readiness() -> Dictionary:")
	var ready_body: String = world.substr(ready_at, world.find("\nfunc ", ready_at + 10) - ready_at)
	check(ready_body.contains("if ready and not _boot_kinds_preadmitted:") and ready_body.find("_preadmit_active_kinds") < ready_body.find("return {\"ready\": ready"), "the first ready answer admits the kinds before Loading closes")
	var map_point_at: int = world.find("func prepare_map_point(destination: Vector2) -> bool:")
	var map_point: String = world.substr(map_point_at, world.find("\nfunc ", map_point_at + 10) - map_point_at)
	check(map_point.contains("_preadmit_active_kinds\", destination)"), "a prepared jump admits the destination's kinds under its loading")
	_check_settings_scope()
	print("PREADMIT_MAP_KINDS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func _check_settings_scope() -> void:
	var world := WorldStub.new()
	world.field_map = PlayableField.new()
	world.field_map.data = {"map_id":world.active_map_id,"monster_spawn":[
		{"monster_types":["first","second"]},{"monster_types":["first","third"]},
	]}
	var population := CountingPopulation.new()
	population.world = world
	population.field = world.field_map
	for name: String in ["first","second","third"]: population.records[name] = {"name":name}
	var before: int = POLICY.settings_reads
	var stats: Dictionary = population._preadmit_active_kinds()
	check(population.attempts == ["first","second","third"] and stats.kinds == 3
		and stats.refused == 3 and population.slots.is_empty(),
		"pre-admission retains the kind order and respects every refusal")
	check(POLICY.settings_reads - before == 1, "one settings verification for an entire pre-admission")
	POLICY.settings()
	check(POLICY.settings_reads - before == 2, "after pre-admission outside callers verify settings again")
	before = POLICY.settings_reads
	population._preadmit_active_kinds()
	check(POLICY.settings_reads - before == 1 and POLICY._settings_scope == 0,
		"the next pre-admission verifies a fresh selection and closes the scope")
	population.free()
	world.free()
