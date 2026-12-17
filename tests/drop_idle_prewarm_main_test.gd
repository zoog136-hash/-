extends SceneTree
## Map entry work the loading time did not cover continues in idle frames
## (field_population._idle_prewarm_step): on the phone the 3 s loading
## budget of _prewarm_kind_drops ran out before every kind (523.1319 /
## 523.1335: first kills of the rest still spent ~250 ms reading their
## drop membership), and floor pictures stopped at GROUND_PREWARM_MAX.
## Those kinds (and kinds admitted in play) are now warmed one dropped item
## entry per unit, then their membership is built; floor pictures one item
## per unit; IDLE_PREWARM_FRAME_USEC per frame after the entry's own work.
## Checks (actual Main, original pack), with the drop caches emptied to the
## cold state and every admitted kind queued:
## - idle steps drain the queues; every kind's membership is then cached
##   and its first kill builds none (no membership build in the roll);
## - the warmed candidates equal a cold build of the same kind, and the idle
##   steps draw no RNG and change no inventory, gold or slots;
## - a step does at least one unit and stops at the frame budget;
## - the entry summary counters reach the frame hitch report.
##   godot --headless --path <repo> --script res://tests/drop_idle_prewarm_main_test.gd [-- --source523-pack=<root>]
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DROP_IDLE_PREWARM_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _cold() -> void:
	DROPS._current_documents.clear()
	DROPS._roll_memo.clear()
	DROPS._definition_lru.clear()
	DROPS._definition_ids.clear()

func _run() -> void:
	var population_text: String = FileAccess.get_file_as_string("res://scripts/maps/field_population.gd")
	check(population_text.contains("FRAME_HITCH.count(\"drop.prewarm_skipped\"") and population_text.contains("FRAME_HITCH.count(\"drop.prewarm_warmed\""), "the entry's warmed/skipped counts are kept in the frame hitch report")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	# A hunting field (Aden crossroads) whose kinds are admitted on entry.
	if not world.current523_aden_source_active():
		evidence["runtime"] = "original 523 map not active: idle checks skipped"
		_finish(world); return
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	world.portal_cooldown = 0.0
	var moved: Dictionary = world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive)
	check(bool(moved.get("ok", false)), "travel to the Aden crossroads field (%s)" % str(moved.get("reason", "")))
	for frame: int in 120: await process_frame
	var population: Variant = world.field_population
	var catalog: Variant = world.patch523_npc_spells.catalog
	var identities: Array[Dictionary] = []
	var seen: Dictionary = {}
	for name: String in population._preadmit_records:
		var identity: Dictionary = DROPS.substitute_identity(DROPS.identity(population._preadmit_records[name], catalog), -1)
		if not DROPS.native(identity) or identity.get("current_source_admitted") != true: continue
		if seen.has(int(identity.source_npc_id)): continue
		seen[int(identity.source_npc_id)] = true
		identities.append(identity)
	if identities.is_empty():
		evidence["runtime"] = "no admitted original kind on this map: idle checks skipped"
		_finish(world); return
	identities = identities.slice(0, mini(identities.size(), DROPS.DOCUMENT_CACHE_LIMIT))
	# Reference: a cold build of each kind's candidates.
	var reference: Dictionary = {}
	for identity: Dictionary in identities:
		_cold()
		reference[int(identity.source_npc_id)] = DROPS.candidates(identity, world.loot_catalog, true)
	# A released reader should open at most one cold join in the first
	# item unit. Simulate a kill winning the race before the next unit.
	var interrupted := false
	for identity: Dictionary in identities:
		var npc: int = int(identity.source_npc_id)
		if DROPS.drop_item_ids(npc).is_empty(): continue
		_cold()
		population._idle_drop_queue.clear()
		population._idle_drop_queue.append({"identity":identity, "items":null, "index":0})
		population._idle_drop_unit(1)
		var job: Dictionary = population._idle_drop_queue[0]
		var first_id: int = job.items[0]
		if first_id <= 0: continue
		ROWS.release_caches()
		var seed_before: int = world.rng.state
		population._idle_drop_unit(1)
		check(ROWS._relations.has("ItemBonus:ItemClassID") and not ROWS._relations.has("ItemClassLimit:ItemClassID"), "separate cold item joins")
		check(job.index == 0 and not DROPS._definition_ids.has(str(first_id)) and not DROPS.membership_cached(npc), "no partially published item or membership")
		var real: Dictionary = DROPS.candidates(identity, world.loot_catalog, true)
		population._idle_drop_unit(1)
		check(population._idle_drop_queue.is_empty() and var_to_str(real) == var_to_str(reference[npc]), "interrupted job yields to the ordinary kill owner")
		check(world.rng.state == seed_before, "interruption does not draw")
		interrupted = true
		break
	check(interrupted, "a real Aden drop item was exercised")
	ROWS.release_caches()
	# Cold caches, every kind queued as if the loading time had run out.
	_cold()
	population._idle_drop_queue.clear()
	population._idle_ground_queue.clear()
	population._idle_ground_seen.clear()
	for identity: Dictionary in identities: population._idle_drop_queue.append({"identity":identity, "items":null, "index":0})
	var rng_state: int = world.rng.state
	var inventory: Dictionary = world.inventory.duplicate(true)
	var gold: int = int(world.gold)
	var slot_count: int = population.slots.size()
	population.set_process(false)
	var steps: int = 0
	var step_usec: Array = []
	var builds_before: int = DROPS.membership_builds
	while population.idle_prewarm_pending() and steps < 100000:
		var started: int = Time.get_ticks_usec()
		population._idle_prewarm_step()
		step_usec.append(Time.get_ticks_usec() - started)
		steps += 1
	population.set_process(true)
	step_usec.sort()
	evidence["idle"] = {"kinds": identities.size(), "steps": steps, "step_usec_median": step_usec[step_usec.size() / 2] if not step_usec.is_empty() else 0,
		"step_usec_max": step_usec[-1] if not step_usec.is_empty() else 0, "memberships_built": DROPS.membership_builds - builds_before}
	check(not population.idle_prewarm_pending() and steps > 1, "idle steps drain the queues over several frames (%d steps)" % steps)
	check(world.rng.state == rng_state and world.inventory == inventory and int(world.gold) == gold and population.slots.size() == slot_count, "idle steps draw no RNG and change no bag, gold or slots")
	var all_cached: bool = true
	var same: bool = true
	var builds: int = DROPS.membership_builds
	for identity: Dictionary in identities:
		var npc: int = int(identity.source_npc_id)
		if not DROPS.membership_cached(npc): all_cached = false
		var warmed: Dictionary = DROPS.candidates(identity, world.loot_catalog, true)
		if var_to_str(warmed) != var_to_str(reference[npc]): same = false; evidence["mismatch"] = npc
	check(all_cached, "every queued kind's membership is cached after the idle steps")
	check(DROPS.membership_builds == builds, "the first kill after the idle steps builds no membership")
	check(same, "warmed candidates equal a cold build of each kind")
	# A step does one unit at least and stops at the budget: with a single
	# unit queued, one step drains it; a long queue needs several steps.
	population._queue_idle_ground(2147483000)
	population._idle_prewarm_step()
	check(not population.idle_prewarm_pending(), "a step takes at least one unit")
	_finish(world)

func _finish(world: Node) -> void:
	print("DROP_IDLE_PREWARM_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "idle drop prewarm on the Aden crossroads field")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
