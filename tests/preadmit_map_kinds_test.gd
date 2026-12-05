extends SceneTree
## Entering a map admits the NPC kinds its active regions spawn while the map
## is configured (loading), so the first actor of a kind no longer pays the
## original NPC closure in a gameplay frame. Only admission happens there: the
## step follows the actor's own projection path and creates nothing.
var checks: int = 0
var failures: Array[String] = []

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
	var at: int = source.find("func _preadmit_active_kinds(at: Vector2 = Vector2.INF) -> Dictionary:")
	var body: String = source.substr(at, source.find("\nfunc ", at + 10) - at)
	check(body.contains("if not _preadmit_region(region, at) and str(region.get(\"mode\",\"normal\")) != \"boss\": continue") and source.contains("if not at.is_finite(): return _zone_active(region)"), "regions that spawn on entry or around a prepared jump destination, plus every boss region (user 2026-12-05)")
	check(body.contains("_patch523_resolved_admission(base)") and body.contains("SOURCE_M_PORT.apply(resolved.record, map_id)") and body.contains("bindings.apply(record, host_map)") and body.contains("catalog.project_actor_record(base508.npc_record(npc_id, bound))"), "the actor's own projection path")
	check(not body.contains("_spawn_slot") and not body.contains("rng") and not body.contains("slots.append") and not body.contains("remaining"), "no actor, slot, RNG or timer change")
	check(body.contains("FRAME_HITCH.detail(\"spawn.preadmit_kinds\""), "recorded for the phone performance log")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var ready_at: int = world.find("func loading_readiness() -> Dictionary:")
	var ready_body: String = world.substr(ready_at, world.find("\nfunc ", ready_at + 10) - ready_at)
	check(ready_body.contains("if ready and not _boot_kinds_preadmitted:") and ready_body.find("_preadmit_active_kinds") < ready_body.find("return {\"ready\": ready"), "the first ready answer admits the kinds before Loading closes")
	var map_point_at: int = world.find("func prepare_map_point(destination: Vector2) -> bool:")
	var map_point: String = world.substr(map_point_at, world.find("\nfunc ", map_point_at + 10) - map_point_at)
	check(map_point.contains("_preadmit_active_kinds\", destination)"), "a prepared jump admits the destination's kinds under its loading")
	print("PREADMIT_MAP_KINDS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
