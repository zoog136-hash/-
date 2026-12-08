extends SceneTree
## base508_monster_context.context() reads the category, attack, attribute
## and schedule rows only when no frozen shared copy exists for them yet; a
## cached row was looked up and copied again only to be discarded (Aden's
## 1,355 spawn contexts name 224 NPCs: first Land 4 entry pop.roster 329-345 ->
## ~276 ms on a PC). The joined context must stay exactly the same.
## Always: shared_cached() returns only rows made under the current archive.
## With --source523-pack=<root>: every Aden spawn key's context (and roster
## record) built with a cold shared cache equals the warm one byte for byte,
## and shares the same frozen rows.
##   godot --headless --path <repo> --script res://tests/monster_context_shared_lookup_test.gd [-- --source523-pack=<root>]
const CONTEXT = preload("res://scripts/monsters/base508_monster_context.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const FULL = preload("res://scripts/monsters/base508_authoritative_catalog.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var aden_ran: bool = false

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok and failures.size() < 20:
		failures.append(label)
		printerr("MONSTER_CONTEXT_SHARED_LOOKUP_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var saved: Array = [CONTEXT._shared_rows, CONTEXT._shared_archive]
	CONTEXT._shared_rows = {"probe": {"a": 1}}
	CONTEXT._shared_archive = "another archive"
	check(CONTEXT.shared_cached("probe") == null, "a row made under another archive is not reused")
	CONTEXT._shared_rows = saved[0]
	CONTEXT._shared_archive = saved[1]
	await _aden_contexts()
	print("MONSTER_CONTEXT_SHARED_LOOKUP_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, aden_ran, "Aden spawn contexts cold vs warm")))
	quit(0 if failures.is_empty() else 1)

func _aden_contexts() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	if SOURCE.identity().is_empty() or not world.current523_aden_source_active():
		evidence["runtime"] = "original definitions not installed: Aden contexts skipped"
		world.queue_free(); await process_frame; return
	aden_ran = true
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive)
	for frame: int in 5: await process_frame
	var keys: Array = []
	for region: Variant in world.field_map.data.get("monster_spawn", []):
		if region is Dictionary and region.has("source_m_key"): keys.append([str(region.source_m_key), bool(region.get("source_m_allow_contextual", false))])
	world.queue_free()
	await process_frame
	check(keys.size() > 100, "Aden has its spawn keys (%d)" % keys.size())
	# Cold: every context builds its shared rows; warm: every row is cached.
	CONTEXT._shared_rows = {}
	var cold: Array = []
	for key: Array in keys: cold.append(_build(key))
	var warm_started: int = Time.get_ticks_usec()
	var warm: Array = []
	for key: Array in keys: warm.append(_build(key))
	var warm_ms: float = float(Time.get_ticks_usec() - warm_started) / 1000.0
	var same: int = 0
	var shared: int = 0
	for index: int in keys.size():
		if var_to_bytes(cold[index]) == var_to_bytes(warm[index]): same += 1
		var a: Dictionary = cold[index].context
		var b: Dictionary = warm[index].context
		if a.get("ok", false) and is_same(a.native_attacks, b.native_attacks) and is_same(a.native_attributes, b.native_attributes) \
				and is_same(a.category, b.category) and is_same(a.native_schedules, b.native_schedules): shared += 1
		elif not a.get("ok", false): shared += 1
	check(same == keys.size(), "every Aden context and roster record is identical cold and warm (%d/%d)" % [same, keys.size()])
	check(shared == keys.size(), "warm contexts reuse the same frozen shared rows (%d/%d)" % [shared, keys.size()])
	evidence["runtime"] = {"keys": keys.size(), "warm_roster_and_context_ms": snappedf(warm_ms, 0.1)}

func _build(key: Array) -> Dictionary:
	var ids: Dictionary = FULL.parse_key(str(key[0]))
	return {"context": CONTEXT.context(int(ids.npc_id), int(ids.view_id), int(ids.link_id)), "roster": ROSTER.for_spawn(str(key[0]), "aden_world", "", bool(key[1]))}
