extends SceneTree
## 어둠의 수련 던전 1~4층 (Lands 48401-48431): anyone can walk in, but every
## monster pack is a DaynightSpawnPack and was held, so floors 1-3 were empty
## and floor 4 had one hidden 감시자 only. Actual Main with the original pack:
## the walk-in portal or the stairs lead to each floor, each of its four [낮]
## kinds stands there with its original body, and on floor 4 the boss 칠흑의
## 군단장 듀라한 stands where the player can walk to. From 18:00 to 06:00 KST the
## same places spawn each kind's [밤] class with its own HP, reward and drops,
## and one standing at dusk stays; the boss has no night class. A beaten normal
## monster is due again after a second as on other fields, the boss as before.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
## [floor, Land the player walks in from, its [낮] NpcClasses].
const FLOORS: Array = [[48401, 4, [75411, 75421, 75431, 75441]], [48411, 48401, [75451, 75461, 75471, 75481]],
	[48421, 48411, [75611, 75621, 75631, 75641]], [48431, 48421, [75651, 75661, 75671, 75681]]]
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
## 2026-12-07 12:00 and 22:00 KST.
const NOON: int = 1796612400
const EVENING: int = NOON + 10 * 3600
const BOSS: int = 75881
const LEVEL: int = 95
## The bodies are read on workers: wait by the clock, not by frames.
const WAIT_MSEC: int = 45000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DARK_TRAINING_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--dark-training" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("DARK_TRAINING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "어둠의 수련 던전 monsters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> int: return int(world.orim_current_land().get("land_id", -1))

static func npc_of(region: Dictionary) -> int: return int(str(region.source_m_key).split(":")[2])

func play() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		# AI users hunt here too: one they beat is back only after a minute or two.
		world.ai_users.set_enabled(false)
		for floor_row: Array in FLOORS:
			world.level = LEVEL
			if walk_in(floor_row[1], floor_row[0]): await inhabited(floor_row[0], floor_row[2])
	world.queue_free()
	await process_frame

func walk_in(from: int, land: int) -> bool:
	var controller: RefCounted = world._aden_play_controller()
	for portal: Dictionary in DEF.related("Portal", "SourceLandID", from):
		if int(DEF.row("Territories", int(portal.TargetTerritoryID)).get("LandID", -1)) != land: continue
		world.portal_cooldown = 0.0
		var walked: Dictionary = controller.use_walk_in_portal(int(portal.ID))
		return check(walked.ok and here() == land, "Land %d leads to %d: %s" % [from, land, str(walked.get("reason", ""))])
	return check(false, "a portal from Land %d to %d" % [from, land])

func inhabited(land: int, kinds: Array) -> void:
	var regions: Array = world.field_map.data.monster_spawn
	var arrival: Vector2 = world.player.global_position
	world.field_population.now_override = NOON
	var shown: Dictionary = {}
	for kind: int in kinds:
		var own: Array = regions.filter(func(region: Dictionary) -> bool: return npc_of(region) == kind)
		if check(not own.is_empty(), "Land %d places %d" % [land, kind]):
			shown[kind] = await stands(own[0], kind)
			shown["%d night" % kind] = await at_night(own[0], kind)
	if land == FLOORS[0][0]: await comes_back(regions.filter(func(region: Dictionary) -> bool: return npc_of(region) == kinds[0])[0], kinds[0])
	if land == 48431:
		var bosses: Array = regions.filter(func(region: Dictionary) -> bool: return npc_of(region) == BOSS)
		world.field_population.now_override = EVENING
		if check(bosses.size() == 1 and bosses[0].mode == "boss", "Land %d places its boss once" % land):
			shown[BOSS] = await stands(bosses[0], BOSS)
			var living: Node = alive(bosses[0])
			check(living != null and living.shows_boss_marker(), "the boss carries its mark")
			check(living != null and not world.field_map.path(arrival, living.global_position).is_empty(), "the player can walk from the arrival to the boss")
			if living != null: boss_waits(bosses[0], living)
	evidence[str(land)] = {"regions":regions.size(), "shown":shown}

func alive(region: Dictionary) -> Node:
	for slot: Dictionary in world.field_population.slots:
		if slot.region.id == region.id and is_instance_valid(slot.monster) and not slot.monster.dead: return slot.monster
	return null

## The name of a living monster of `region` with its original body, or "".
func stands(region: Dictionary, kind: int) -> String:
	var field: Object = world.field_map
	var near: Dictionary = field.nearest_clear_point(field.coordinates.to_world(Vector2((region.source_rect as Rect2i).get_center())))
	if near.ok: world.player.global_position = near.position
	var until: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < until:
		await process_frame
		again(region)
		var monster: Node = alive(region)
		if monster != null and monster.source_m_npc_id == kind and is_instance_valid(monster.source_m_view): return "" if not check(monster.hp > 0, "%s lives" % monster.monster_name) else str(monster.monster_name)
		# One that came at the real hour before the clock was set.
		elif monster != null and monster.source_m_npc_id != kind: replace(region)
	var held: Array = world.field_population.slots.filter(func(slot: Dictionary) -> bool: return slot.region.id == region.id).map(func(slot: Dictionary) -> Array: return [slot.get("remaining"), slot.get("patch523_spawn_hold", ""), is_instance_valid(slot.monster)])
	check(false, "%d stands with its original body at %s: %s" % [kind, region.id, held])
	return ""

## The day monster stays at dusk; after its death the night class of the same
## kind takes the place, and the day class again in the morning.
func at_night(region: Dictionary, day_kind: int) -> String:
	var night_kind: int = FORMS.night_form(day_kind)
	var day: Node = alive(region)
	if not check(night_kind > 0 and day != null, "%d has a night class" % day_kind): return ""
	var day_hp: int = day.max_hp
	var day_exp: int = day.exp_reward
	world.field_population.now_override = EVENING
	for frame: int in 30: await process_frame
	check(alive(region) == day and day.source_m_npc_id == day_kind, "%d stays at dusk" % day_kind)
	replace(region)
	var shown: String = await stands(region, night_kind)
	var night: Node = alive(region)
	if night != null: check(night.max_hp > day_hp and night.exp_reward > day_exp and int(night.loot_source_identity.get("source_npc_id", 0)) == night_kind, "%d is the stronger night class with its own drops: %s" % [night_kind, [day_hp, night.max_hp, day_exp, night.exp_reward, night.loot_source_identity.get("source_npc_id")]])
	world.field_population.now_override = NOON
	replace(region)
	await stands(region, day_kind)
	return shown

## Beaten at 17:59:59, its place is due again after a second as on any other
## field, not after 60-120 s, and what comes is already the night class.
func comes_back(region: Dictionary, day_kind: int) -> void:
	var population: Node = world.field_population
	population.now_override = NOON
	if await stands(region, day_kind) == "": return
	population.now_override = NOON + 6 * 3600 - 1
	var slot: Dictionary = population.slots.filter(func(entry: Dictionary) -> bool: return entry.region.id == region.id and is_instance_valid(entry.monster) and not entry.monster.dead)[0]
	var monster: Node = slot.monster
	monster.hp = 1
	monster.take_damage(1000000)
	if slot.monster == monster: population.release(monster)
	check(is_equal_approx(float(slot.remaining), 1.0), "%d is due again after a second: %s" % [day_kind, slot.remaining])
	population.now_override += 1
	var beaten: int = Time.get_ticks_msec()
	while not is_instance_valid(slot.monster) and Time.get_ticks_msec() - beaten < WAIT_MSEC:
		await process_frame
		if Time.get_ticks_msec() - beaten > 3000: again(region)
	evidence["back_after_ms"] = Time.get_ticks_msec() - beaten
	check(is_instance_valid(slot.monster) and slot.monster.source_m_npc_id == FORMS.night_form(day_kind), "beaten before 18:00, back after it as the night class")

## The boss keeps its own return time.
func boss_waits(region: Dictionary, boss: Node) -> void:
	var population: Node = world.field_population
	boss.hp = 1
	boss.take_damage(1000000)
	population.release(boss)
	var wait: float = float(population.boss_director.state_for(str(world.field_map.data.map_id), region).ready_at) - Time.get_unix_time_from_system()
	check(absf(wait - float(region.respawn_time)) < 5.0 and wait > 60.0, "the boss returns after its own time: %.0f of %.0f s" % [wait, region.respawn_time])
	evidence["boss_wait_s"] = roundi(wait)

## Nothing returns in view: a point in view waits 3 s, and each refused point
## doubles the wait for the next try. The player stands in the middle of the place here: ask again.
func again(region: Dictionary) -> void:
	for slot: Dictionary in world.field_population.slots:
		if slot.region.id != region.id or is_instance_valid(slot.monster) or not is_finite(float(slot.remaining)): continue
		slot.spawn_failures = 0
		slot.remaining = minf(float(slot.remaining), 0.5)

## The place's monster dies and its place is due again at once.
func replace(region: Dictionary) -> void:
	for slot: Dictionary in world.field_population.slots:
		if slot.region.id != region.id or not is_instance_valid(slot.monster): continue
		var monster: Node = slot.monster
		monster.hp = 1
		monster.take_damage(1000000)
		if slot.monster == monster: world.field_population.release(monster)
		slot.remaining = 0.0
