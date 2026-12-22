extends SceneTree
## A boss slot spawns the same authored encounter life after life. Its original
## admission is checked once per definition selection and reused, like the
## hunting spot slots (field_population.gd _keep_admission): the same boss, the
## same dice, and every change of the record or the definitions is checked again.
## Actual Main; the boss lives need the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const POPULATION = preload("res://scripts/maps/field_population.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node
var population: Node

class Counted extends POPULATION:
	var asked: int = 0
	func _patch523_resolved_admission(record: Dictionary) -> Dictionary:
		asked += 1
		return super._patch523_resolved_admission(record)

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BOSS_SPAWN_ADMISSION_FAIL: ", label)
	return ok

func slots_and_keys() -> void:
	var pop := Counted.new()
	var normal: Dictionary = {"region":{"mode":"normal"}}
	var boss: Dictionary = {"region":{"mode":"boss"}}
	pop.slots.append_array([normal, boss, {"region":{}}])
	check(pop._boss_slots().size() == 1 and is_same(pop._boss_slots()[0], boss), "only boss slots are searched for a living twin")
	pop.slots.append({"region":{"mode":"boss"}})
	check(pop._boss_slots().size() == 2, "a boss slot added later is searched too")
	pop.slots.pop_back()
	check(pop._boss_slots().size() == 1, "and a removed one no longer")
	pop.records = {"a":{"name":"a"}}
	var record: Dictionary = {"name":"a", "checked":true}
	pop._keep_admission(normal, "a", record)
	check(not normal.has("admission_kept"), "an ordinary slot keeps nothing")
	pop._keep_admission(boss, "a", record)
	check(is_same(pop._kept_admission(boss, "a"), record), "a boss slot keeps its admitted record")
	check(pop._kept_admission(boss, "b").is_empty(), "for that kind only")
	DEFINITIONS._cache_generation += 1
	check(pop._kept_admission(boss, "a").is_empty(), "newly read definitions are checked again")
	pop._keep_admission(boss, "a", record)
	pop.records["a"] = {"name":"a"}
	check(pop._kept_admission(boss, "a").is_empty(), "a replaced record is checked again")
	pop.free()

func clear_life(slot: Dictionary) -> void:
	var old: Variant = slot.get("monster")
	if is_instance_valid(old):
		old.dead = true
		old.free()
	slot.monster = null
	# Ready now: a region's first-visit delay is not this check's subject.
	population.boss_director.states.clear()
	var state: Dictionary = population.boss_director.state_for(str(population.field.data.map_id), slot.region)
	state.ready_at = 0.0
	slot.erase("patch523_spawn_hold")
	slot.erase("background_wait")

func spawn(slot: Dictionary) -> Array:
	# The first original pictures are read off the main thread; ask again until
	# they are ready. The dice are the same at every attempt.
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		slot.remaining = 0.0
		world.rng.seed = 77
		population._spawn_slot(slot)
		if is_instance_valid(slot.monster) or slot.has("patch523_spawn_hold"): break
		await process_frame
	if not is_instance_valid(slot.monster): return []
	var m: TwilightMonster = slot.monster
	return [m.monster_name, m.source_m_npc_id, m.max_hp, m.hp, m.monster_level, m.global_position, m.home_position, m.attack_cooldown, m.source_targeting, m.loot_source_identity, m.is_boss, m.field_boss_presentation, world.rng.state]

## Bosses appear on loaded ground near the player.
func go_near(region: Dictionary) -> bool:
	var field: Object = world.field_map
	var box: Variant = region.get("source_rect", [])
	var middle: Vector2 = Vector2((box as Rect2i).get_center()) if box is Rect2i else (box as Rect2).get_center() if box is Rect2 else Vector2(box[0] + box[2] / 2, box[1] + box[3] / 2) if box is Array and box.size() == 4 else Vector2.INF
	if not middle.is_finite(): return false
	var landing: Dictionary = field.nearest_clear_point(field.coordinates.to_world(middle), 32, func(p: Vector2) -> bool: return not field.is_safe(p))
	if not landing.get("ok", false) or not await world.prepare_map_point(landing.position): return false
	world.player.global_position = landing.position
	world.refresh_map_after_jump()
	for _i: int in 60: await process_frame
	world.set_process(false)
	return true

func lives() -> bool:
	if not PRESENCE.definitions(): return false
	await QA.wait_for_aden_source(self, world)
	population = world.field_population
	population.set_process(false)
	var slot: Dictionary = {}
	var kind: String = ""
	for row: Dictionary in population.slots:
		if str(row.region.get("mode", "normal")) != "boss": continue
		if not await go_near(row.region): continue
		clear_life(row)
		row.erase("admission_kept")
		if (await spawn(row)).is_empty():
			print("BOSS_SPAWN_ADMISSION not here: ", row.region.monster_types, " hold=", row.get("patch523_spawn_hold", ""), " search_failed=", row.get("search_failed", false), " waits=", row.has("background_wait"))
			continue
		slot = row
		kind = str(row.region.monster_types[0])
		break
	if not check(not slot.is_empty(), "a boss of this map spawns"): return true
	# The answer without anything kept: the first life of a slot.
	clear_life(slot)
	slot.erase("admission_kept")
	var fresh: Array = await spawn(slot)
	var kept: Dictionary = slot.get("admission_kept", {})
	if not check(not kept.is_empty() and not fresh.is_empty(), "its first life keeps the admitted record"): return true
	var held: int = kept.record.hash()
	var again: Dictionary = population.SPAWN_POLICY.admit(population.SOURCE_M_PORT.apply(population._patch523_resolved_admission(population.records[kind]).record, str(population.field.data.map_id)), str(population.field.data.map_id))
	check(again.ok and again.record.hash() == held, "the same record a complete check gives")
	clear_life(slot)
	var second: Array = await spawn(slot)
	check(second == fresh, "a later life is the same boss with the same dice: %s / %s" % [fresh, second])
	check(is_same(slot.admission_kept, kept) and kept.record.hash() == held, "and a life changes nothing in the kept record")
	# One living boss per encounter.
	var twin: Dictionary = {"region":slot.region, "index":slot.index, "slot_id":population.slots.size(), "monster":null, "remaining":0.0, "has_spawned":false}
	population.slots.append(twin)
	population._spawn_slot(twin)
	check(twin.monster == null, "a living boss has no twin")
	population.slots.pop_back()
	# A record that no longer passes is held, whatever was kept.
	clear_life(slot)
	var original: Dictionary = population.records[kind]
	var broken: Dictionary = original.duplicate(true)
	broken["sourceId"] = "changed"
	population.records[kind] = broken
	await spawn(slot)
	check(slot.monster == null and str(slot.get("patch523_spawn_hold", "")) == "source_key_mismatch", "a changed record is refused: " + str(slot.get("patch523_spawn_hold", "spawned")))
	population.records[kind] = original
	clear_life(slot)
	check((await spawn(slot)) == fresh, "and the original one spawns again")
	return true

func run() -> void:
	slots_and_keys()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main class selection")
	var ran: bool = await lives()
	print("BOSS_SPAWN_ADMISSION_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, ran, "boss lives on the original Aden field")))
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
