extends SceneTree
## Cost of the full HUD publish's `hud.publish_stats` stage (523.1238: up to
## 510 ms in one frame). The worn-ammo lookup deep-copied every consumable
## journal (consumable_service.export_state()) three or more times per stat
## snapshot, so the stage grew with the save. It now reads the selection in
## place and resolves the ammo once. This test grows the journal to a long
## session's size and checks that:
##   * the stat snapshot, the ammo name and the full publish no longer grow
##     with the journal (budget: within a small margin of the empty journal);
##   * every shown value is unchanged (snapshot == uncached per-stat calls,
##     identical character_state with a small and a large journal);
##   * a vitals/bag publish stays on the light path and equals the full one.
##   godot --headless --path <repo> --script res://tests/hud_publish_stats_cost_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const JOURNAL_ROWS := 1500
const RUNS := 20
var checks: int = 0
var failures: Array[String] = []
var samples: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("HUD_PUBLISH_STATS_COST_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("_run")

func _ms(callable: Callable) -> float:
	var times: Array = []
	for i: int in RUNS:
		var started: int = Time.get_ticks_usec()
		callable.call()
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
	times.sort()
	return snappedf(times[times.size() / 2], 0.001)

func _stats_span(world: Node) -> void:
	world._stat_memo_begin()
	world._character_stats_snapshot()
	world._current_ammo_name()
	world._stat_memo_end()

func _state_json(world: Node) -> String:
	return JSON.stringify(world.hud.character_state, "", true)

func _measure(world: Node, label: String) -> Dictionary:
	return {
		"snapshot_ms": _ms(_stats_span.bind(world)),
		"ammo_ms": _ms(func() -> void: world._current_ammo_name()),
		"full_publish_ms": _ms(func() -> void: world._update_hud()),
		"label": label,
	}

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"):
		_finish(world)
		return
	world.set_process(false)
	# A mid-game bag.
	var added: int = 0
	for record: Variant in world.item_db:
		if added >= 200: break
		if record is Dictionary and not str(record.get("name", "")).is_empty():
			world.inventory[str(record.name)] = 1 + added % 3
			added += 1
	world._update_hud()
	_check_sources()
	check(world._find_catalog_item_record("").is_empty(), "no item record is named \"\" (no worn ammo resolves to the weapon's family)")
	var small: Dictionary = _measure(world, "empty journal")
	var small_state: String = _state_json(world)
	# A long session's consumable journal (one row per used native stack).
	var service: Object = world.consumable_service
	var saved_present: bool = service.source_native_stack_uses_present
	var saved_uses: Variant = service.source_native_stack_uses
	var uses: Dictionary = {}
	for i: int in JOURNAL_ROWS:
		uses["journal_%d" % i] = {"name": "journal row %d" % i, "used": i, "remaining": 3, "receipt": {"schema": 1, "item_class_id": i, "quantity": 10, "reward_id": i, "bless_code_id": 0, "source_sha256": "0123456789abcdef0123456789abcdef"}}
	service.source_native_stack_uses_present = true
	service.source_native_stack_uses = uses
	var copy_ms: float = _ms(func() -> void: service.export_state())
	world._update_hud()
	var big: Dictionary = _measure(world, "%d journal rows" % JOURNAL_ROWS)
	samples = {"small": small, "big": big, "journal_export_copy_ms": copy_ms}
	check(_state_json(world) == small_state, "the published character state does not depend on the journal size")
	# Budget: the stats stage no longer pays for the journal. Before the fix
	# each snapshot copied it 3+ times (about 3 x journal_export_copy_ms).
	var margin: float = maxf(0.5, copy_ms * 0.5)
	check(big.snapshot_ms <= small.snapshot_ms + margin, "stat snapshot does not grow with the journal (%s)" % str(samples))
	check(big.ammo_ms <= small.ammo_ms + margin, "worn ammo lookup does not grow with the journal (%s)" % str(samples))
	check(big.full_publish_ms <= small.full_publish_ms + margin * 2.0, "full publish does not grow with the journal (%s)" % str(samples))
	# The memoized snapshot shows exactly the per-stat values.
	world._stat_memo_begin()
	var snapshot: Dictionary = world._character_stats_snapshot()
	world._stat_memo_end()
	var ammo: String = world._current_ammo_name()
	check(snapshot.weapon_ammo == ammo, "the snapshot shows the worn ammo name")
	check(snapshot.weapon_ammo_count == (int(world.inventory.get(ammo, 0)) if ammo != "" else -1), "the snapshot shows the worn ammo count")
	for key: String in ["melee_damage", "ranged_damage", "magic_damage", "melee_accuracy", "ac", "mr"]:
		var method: String = {"melee_damage": "_melee_damage_stat", "ranged_damage": "_ranged_damage_stat", "magic_damage": "_magic_damage_stat", "melee_accuracy": "_melee_accuracy_stat", "ac": "_effective_ac", "mr": "_effective_mr"}[key]
		check(snapshot[key] == world.call(method), "the snapshot %s equals the uncached stat" % key)
	# A potion's vitals/bag publish stays light with the large journal and
	# equals the full publish.
	world.hp = maxi(1, int(world.hud.character_state.get("max_hp", 100)) / 2)
	var counts: Dictionary = world.hud_publish_counts.duplicate()
	world.publish_hud(world.HUD_VITALS | world.HUD_ITEMS)
	check(int(world.hud_publish_counts.full) == int(counts.full) and int(world.hud_publish_counts.stat_snapshots) == int(counts.stat_snapshots), "the potion publish takes the light path")
	var light: String = _state_json(world)
	var light_bar: Array = [world.hud.hp_bar.value, world.hud.hp_bar.max_value] if world.hud.get("hp_bar") != null else []
	world._update_hud()
	check(_state_json(world) == light, "light publish equals the full publish")
	check(light_bar == ([world.hud.hp_bar.value, world.hud.hp_bar.max_value] if world.hud.get("hp_bar") != null else []), "light publish HP bar equals the full publish")
	service.source_native_stack_uses_present = saved_present
	service.source_native_stack_uses = saved_uses
	_finish(world)

func _check_sources() -> void:
	var stack: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	for name: String in ["static func ammo_record(", "static func ammo_worn(", "static func original_skill_ammo("]:
		var at: int = stack.find(name)
		var body: String = stack.substr(at, stack.find("\nstatic func", at + 1) - at)
		check(at >= 0 and body.find("_ammo_selection(world)") >= 0 and body.find("export_state()") < 0, "%s reads the ammo selection without copying the journals" % name)
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var snap_at: int = world_source.find("func _character_stats_snapshot() -> Dictionary:")
	var snap: String = world_source.substr(snap_at, world_source.find("\nfunc ", snap_at + 1) - snap_at)
	check(snap.count("_current_ammo_name()") == 1, "the stat snapshot resolves the worn ammo once")

func _finish(world: Node) -> void:
	print("HUD_PUBLISH_STATS_COST_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "samples": samples}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
