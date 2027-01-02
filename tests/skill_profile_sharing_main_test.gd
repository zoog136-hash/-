extends SceneTree
## The adopted original skill profiles share their equal sub-values (the same
## buff, bonus and row Dictionaries repeated across skills) after world entry,
## a few profiles per frame (performance, 2026-12-10). Every profile must keep
## its identity and exactly the same content, and nothing may write into the
## shared values afterwards.
##   godot --headless --path . --script res://tests/skill_profile_sharing_main_test.gd -- --source523-pack=<root>
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_PROFILE_SHARING_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("SKILL_PROFILE_SHARING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "shared skill profile values on actual Main")))
	quit(0 if failures.is_empty() else 1)

static func _bytes(profiles: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in profiles: result[id] = var_to_bytes(profiles[id])
	return result

## Distinct Dictionary/Array instances reachable from the profiles.
static func _instances(value: Variant, seen: Dictionary) -> void:
	if value is Dictionary:
		var key: int = hash([0, value])
		for known: Variant in seen.get(key, []):
			if is_same(known, value): return
		if not seen.has(key): seen[key] = []
		seen[key].append(value)
		for child: Variant in (value as Dictionary).values(): _instances(child, seen)
	elif value is Array:
		for child: Variant in value: _instances(child, seen)

static func _count(seen: Dictionary) -> int:
	var total: int = 0
	for group: Array in seen.values(): total += group.size()
	return total

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	var service: Variant = w.get("original_skills")
	if not check(service != null and service.catalog != null, "original skill service is configured"): return
	var source = service.catalog._plain523
	# Open what the skill tick may already have put away.
	for id: String in source._folded.keys(): source.profile_of(id)
	source._folded = {}
	source.fold_ids = {}
	var profiles: Dictionary = source.profiles
	if not check(not profiles.is_empty(), "original profiles are adopted"): return
	# Restart the sharing on the adopted profiles so its effect is measured here
	# (the skill tick may already have started it).
	var before: Dictionary = _bytes(profiles)
	var identities: Dictionary = {}
	for id: String in profiles: identities[id] = profiles[id]
	var seen_before: Dictionary = {}
	_instances(profiles.values(), seen_before)
	source._share_pending = PackedStringArray(profiles.keys())
	source._share_pool = {}
	var steps: int = 0
	while source.share_profile_values_step(): steps += 1
	evidence["profiles"] = profiles.size()
	evidence["steps_at_budget"] = steps + 1
	check(source._share_pending.is_empty() and source._share_pool.is_empty(), "sharing finishes and drops its pool")
	var seen_after: Dictionary = {}
	_instances(profiles.values(), seen_after)
	evidence["instances"] = [_count(seen_before), _count(seen_after)]
	check(_count(seen_after) < _count(seen_before), "equal sub-values are shared (fewer instances)")
	var same_identity: bool = true
	for id: String in identities:
		if not is_same(profiles[id], identities[id]): same_identity = false
	check(same_identity, "every profile keeps its own Dictionary")
	check(_bytes(profiles) == before, "every profile keeps exactly the same content")
	_folding(service.catalog, source, before)
	# Runtime paths that read the profiles must not write into shared values.
	for record: Dictionary in service.catalog.records: service.catalog.resolve(record)
	var cast: int = 0
	for record: Dictionary in service.catalog.class_records():
		if cast >= 6 or bool(record.get("runtime_blocked", false)): continue
		w.call("_cast_job_skill", str(record.get("name", "")), false)
		cast += 1
		for i: int in 3: await process_frame
	service.import_state(service.export_state())
	for i: int in 30: await process_frame
	evidence["casts"] = cast
	for id: String in before: source.profile_of(id)
	check(_bytes(profiles) == before, "no runtime path wrote into a shared profile value")
	w.queue_free()
	await process_frame

## The other classes' profiles are put away as bytes and read back equal.
func _folding(catalog: Object, source: Object, before: Dictionary) -> void:
	source._share_pending = PackedStringArray(source.profiles.keys())
	var steps: int = 0
	while catalog.share_profiles_step(): steps += 1
	var others: Array = catalog.records.filter(func(record: Dictionary) -> bool: return not catalog.permitted(record) and before.has(str(record.id))).map(func(record: Dictionary) -> String: return str(record.id))
	evidence["put_away"] = [others.size(), steps + 1]
	check(others.size() > 300 and others.all(func(id: String) -> bool: return source._folded.has(id) and not source.profiles.has(id)), "the other classes' profiles are put away")
	check(catalog.class_records().all(func(record: Dictionary) -> bool: return not before.has(str(record.id)) or source.profiles.has(str(record.id))), "the class's own stay open")
	check(source.profile_count() == before.size() and not source.has_profile("absent") and source.profile_of("absent").is_empty() and source.row_of("absent").is_empty() and source.glance("absent").is_empty(), "every profile is still known, an absent one is not")
	var same: bool = true
	for id: String in others: same = same and source.has_profile(id) and var_to_bytes(source.glance(id)) == before[id] and is_same(source.row_of(id), source.glance(id).row) and not source.profiles.has(id)
	check(same, "a look gives the same keys, order and number types and leaves the profile put away")
	# A stage reader opens through the plain one, with the stage's rows.
	var stages: Dictionary = {"spell":{int(source.row_of(others[0]).ID):1}, "buff":{}}
	var staged: Object = source.STAGES.staged(source, stages)
	check(staged.profile_count() == before.size() and var_to_bytes(staged.profile_of(others[0])) == var_to_bytes(source.STAGES._profile(source.glance(others[0]), stages)) and is_same(staged.profile_of(others[1]), source.profile_of(others[1])), "a stage reader gives the stage's rows of a profile put away")
	var opened: Dictionary = source.profile_of(others[0])
	check(var_to_bytes(opened) == before[others[0]] and opened.is_read_only() and is_same(source.profile_of(others[0]), opened), "an opened profile is equal, read-only and the same one each time")
