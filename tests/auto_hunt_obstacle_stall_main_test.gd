extends SceneTree
## AUTO hunt beside obstacles on actual Main with the installed 523 pack (user
## 2026-12-21: "자동사냥중에 장애물들 있으면 스킬은 쓰는데 타격이 안되거나 ... 조작할때까지
## 계속 가만히 서있어").
##
## Duels: one real monster of the field's own population and the player are put
## on seeded positions next to blocked cells, AUTO is switched on, and the real
## frame loop runs until the first attack lands or the time limit. Counted:
## - stalls: the player neither moved nor landed an attack for STALL_SECONDS;
## - no-hit casts: a paid cast whose flight the map stopped, or whose marker
##   or impact failed the sight check.
## Hunt: AUTO hunts the untouched population; the same counters.
## Walk: the player's and a monster's own steps along routes, without actors.
## The walls themselves are asserted: no attack lands without sight.
##   --stall-jobs=기사,요정,마법사  --stall-duels=N  --stall-areas=N  --stall-hunt=SECONDS
##   --stall-walk=ROUTES  --stall-chosen=N (a monster without a route: tapped, then AUTO's own)
##   --stall-pick=0,2 (only these areas)  --stall-only=3 (only this duel)  --stall-trace
##   --stall-report-only (print the numbers of a base commit without asserting)
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const STALL_SECONDS: float = 3.0
const STALL_DISTANCE: float = 8.0
const DUEL_SECONDS: float = 25.0
const DUEL_HITS: int = 3
## Hunt only: a chosen target keeps this HP, so the window covers many targets.
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const KILL_ASSIST_HP: int = 60
var world: Node
var failures: Array[String] = []
var checks: int = 0
var log_rows: Array = []
var landed: int = 0
var landed_blind: int = 0
var casts: Dictionary = {}
var watched: Array = []
var tracing: bool = false
var target_probe: Node2D = Node2D.new()

## The flight owner of play with its outcomes written down.
class Flights extends TwilightCombatFlights:
	var probe: Object
	func launch(from: Vector2, target: Node2D, kind: String, impact: Callable, speed: float = 1100.0, delay: float = 0.0, options: Dictionary = {}) -> void:
		var world_node: Node = probe.world
		if target == world_node.player or not target is TwilightMonster:
			super.launch(from, target, kind, impact, speed, delay, options)
			return
		var entry: Dictionary = {"state":"flying", "normal":not options.has("source_spell_ammo_id") and not options.has("obstruction")}
		var given: Dictionary = options.duplicate()
		if options.has("obstruction"):
			var clear: Callable = options.obstruction
			given["obstruction"] = func(a: Vector2, b: Vector2) -> bool:
				var ok: bool = clear.call(a, b)
				if not ok and entry.state == "flying":
					entry.state = "obstructed"
					probe.flight_lost(entry, target)
				return ok
		super.launch(from, target, kind, func() -> void:
			if entry.state == "flying":
				entry.state = "arrived"
				probe.arrived(target)
			impact.call(), speed, delay, given)

func count(key: String) -> void: casts[key] = int(casts.get(key, 0)) + 1

func flight_lost(_entry: Dictionary, _target: Node) -> void: count("flight_obstructed")

func arrived(target: Node) -> void:
	if world._has_line_of_sight_world(world.player.global_position, target.global_position):
		landed += 1
		count("landed")
	else: count("impact_without_sight")

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_HUNT_OBSTACLE_FAIL ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func option(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--stall-" + name + "="): return value.get_slice("=", 1)
	return fallback

func live(m: Variant) -> bool:
	return is_instance_valid(m) and m is TwilightMonster and not m.dead and not m.is_queued_for_deletion() \
		and m.permits_auto_selection() and not str(m.get_script().resource_path).contains("ai_user")

## Every registered player attack: its own dictionary says whether it landed.
func watch_attacks() -> void:
	var pending: Dictionary = world.pending_attack
	if not pending.is_empty() and (watched.is_empty() or not is_same(watched[-1].action, pending)):
		watched.append({"action":pending, "at":Time.get_ticks_msec(), "normal":bool(pending.get("normal", false)) , "kind":str(pending.get("kind", "")), "open":true})
		count("normal" if bool(pending.get("normal", false)) else ("area" if pending.has("area_skill") else "skill"))
		if watched.size() > 64: watched.pop_front()
	for row: Dictionary in watched:
		if not row.open or is_same(row.action, pending): continue
		if row.normal and row.kind == "melee":
			row.open = false
			if bool(row.action.get("impact_resolved", false)):
				landed += 1
				count("landed")
			else: count("melee_marker_lost")
		else: row.open = false

func equip(job: String) -> void:
	world.level = 80
	# Original monster dice kill the bare fixture character between two parts of
	# the test, and a dead one never hunts. This test is about obstacles.
	world.max_hp = 100000000
	world.hp = world.max_hp
	var catalog: Object = world.original_skills.catalog
	var type: String = {"기사":"한손검", "요정":"활", "마법사":"지팡이"}.get(job, "한손검")
	for item: Variant in world.catalog_db.get("아이템", []):
		if item is Dictionary and str(item.get("slot", "")) == "weapon" and not bool(item.get("source_test_item", false)) and world._normalized_weapon_type(str(item.get("type", ""))) == type:
			world._equip_or_acquire_item(item)
			if world._current_weapon_type() == type: break
	world.inventory["화살"] = 100000
	for index: int in 5: world._on_quickslot_edit_requested("auto_off", index, -1)
	if job == "마법사":
		var bolt: Dictionary = catalog.record_for("에너지 볼트")
		catalog.learned[str(bolt.id)] = 1
		catalog.revision += 1
		world._rebuild_skill_record_index()
		world._on_quickslot_assignment_requested(0, "skill_auto", str(bolt.id))
	print("AUTO_HUNT_OBSTACLE_JOB ", JSON.stringify({"job":job, "weapon":world._current_weapon_type(), "kind":world._current_attack_kind(), "range_cells":world._current_attack_range_cells(), "slot0":world.quickslots[0]}))

func open_share(rect: Rect2i) -> float:
	var open: int = 0
	var total: int = 0
	for y: int in range(rect.position.y, rect.end.y, maxi(1, rect.size.y / 12)):
		for x: int in range(rect.position.x, rect.end.x, maxi(1, rect.size.x / 12)):
			total += 1
			if world.field_map.walkable(world.field_map.coordinates.to_world(Vector2(x, y))): open += 1
	return float(open) / maxi(1, total)

## Hunting territories with the most obstacles among their floor, apart from each other.
func areas(limit: int) -> Array:
	var by_rect: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i or str(region.get("mode", "")) == "boss": continue
		var rect: Rect2i = region.source_rect
		if rect.get_area() > 6000 or rect.get_area() < 400: continue
		by_rect[rect] = int(by_rect.get(rect, 0)) + 1
	var rows: Array = []
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) < 4: continue
		var share: float = open_share(rect)
		if share < 0.45 or share > 0.9: continue
		rows.append([absf(share - 0.65), rect, share, by_rect[rect]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
	var result: Array = []
	for row: Array in rows:
		var apart: bool = true
		for kept: Array in result: apart = apart and Vector2(kept[1].get_center()).distance_to(row[1].get_center()) > 250.0
		if apart: result.append(row)
		if result.size() >= limit: break
	return result

func blocked_near(cell: Vector2i, reach: int) -> bool:
	for y: int in range(-reach, reach + 1):
		for x: int in range(-reach, reach + 1):
			if world.field_map.value_at(cell + Vector2i(x, y), true) == 0: return true
	return false

## The sight gate that admits a cast against the flight check of the same shot,
## stepped as combat_flights does (1050 px/s at 60 Hz), on the area's own cells.
func geometry(rect: Rect2i, reach: int) -> Dictionary:
	var field: Object = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var result: Dictionary = {"in_sight":0, "flight_stopped":0, "one_way":0}
	for i: int in 40000:
		var a := Vector2(random.randf_range(rect.position.x, rect.end.x), random.randf_range(rect.position.y, rect.end.y))
		var start: Vector2 = field.coordinates.to_world(a)
		var foe: Vector2 = field.coordinates.to_world(a + Vector2(random.randf_range(-reach, reach), random.randf_range(-reach, reach)))
		if not blocked_near(field.world_to_cell(start), 1) or not body_fits(start) or not body_fits(foe): continue
		var sight: bool = world._has_line_of_sight_world(start, foe)
		if sight != world._has_line_of_sight_world(foe, start): result.one_way += 1
		if not sight: continue
		result.in_sight += 1
		var release: Vector2 = start + Vector2(14, -42)
		target_probe.global_position = foe
		var steps: int = maxi(1, ceili(release.distance_to(foe) / 17.5))
		for step: int in steps:
			if not world.original_skills._flight_clear(release.lerp(foe, float(step) / steps), release.lerp(foe, float(step + 1) / steps), release, start, weakref(target_probe)):
				result.flight_stopped += 1
				break
	return result

## Routes alone: the player's own physics step walks seeded routes between
## random foot points beside obstacles, without actors. A route the search
## returned must be walked to its end; a halt is reported with its geometry.
func walk_routes(rect: Rect2i, count: int) -> Dictionary:
	var field: Object = world.field_map
	var p: TwilightPlayer = world.player
	var random := RandomNumberGenerator.new()
	random.seed = 1221 + rect.position.x
	var result: Dictionary = {"routes":0, "halted":0, "examples":[]}
	var tries: int = 0
	while int(result.routes) < count and tries < count * 60:
		tries += 1
		var a := Vector2(random.randf_range(rect.position.x, rect.end.x), random.randf_range(rect.position.y, rect.end.y))
		var start: Vector2 = field.coordinates.to_world(a)
		var foe: Vector2 = field.coordinates.to_world(a + Vector2(random.randf_range(-9, 9), random.randf_range(-9, 9)))
		if not blocked_near(field.world_to_cell(start), 1) or not body_fits(start) or not body_fits(foe): continue
		var path: PackedVector2Array = world.find_world_path(start, foe)
		if path.is_empty(): continue
		result.routes += 1
		await physics_frame
		p.global_position = start
		p.velocity = Vector2.ZERO
		p.set_click_path(path, foe)
		var still: int = 0
		for step: int in 1800:
			if step % 120 == 119: await physics_frame
			var before: Vector2 = p.global_position
			p._physics_step(1.0 / 60.0)
			if p.path_index >= p.click_path.size(): break
			still = still + 1 if p.global_position.distance_to(before) < 0.01 else 0
			if still >= 90:
				result.halted += 1
				var next: Vector2 = p.click_path[p.path_index]
				var origin: Vector2 = Vector2(field.coordinates.origin)
				if result.examples.size() < 6: result.examples.append({"at":[field.coordinates.world_to_grid(p.global_position).x + origin.x, field.coordinates.world_to_grid(p.global_position).y + origin.y], "next":[field.coordinates.world_to_grid(next).x + origin.x, field.coordinates.world_to_grid(next).y + origin.y],
					"line":field.line_clear(p.global_position, next), "leg":p._route_cell_leg_to(next), "again":world.find_world_path(p.global_position, foe).size(), "same":world.find_world_path(p.global_position, foe).slice(0, 1) == p.click_path.slice(p.path_index, p.path_index + 1), "index":p.path_index, "size":p.click_path.size(), "open":field.walkable(p.global_position)})
				break
		p.clear_click_path()
	return result

## The same for a real monster's own pursuit step (_move_toward), including
## its 0.65 s repath, toward a standing point.
func monster_routes(rect: Rect2i, count: int, monster: TwilightMonster) -> Dictionary:
	var field: Object = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 77 + rect.position.x
	var result: Dictionary = {"routes":0, "halted":0, "examples":[]}
	var tries: int = 0
	while int(result.routes) < count and tries < count * 60:
		tries += 1
		var a := Vector2(random.randf_range(rect.position.x, rect.end.x), random.randf_range(rect.position.y, rect.end.y))
		var start: Vector2 = field.coordinates.to_world(a)
		var goal: Vector2 = field.coordinates.to_world(a + Vector2(random.randf_range(-9, 9), random.randf_range(-9, 9)))
		if not blocked_near(field.world_to_cell(start), 1) or not body_fits(start) or not body_fits(goal): continue
		if world.find_world_path(start, goal).is_empty(): continue
		result.routes += 1
		await physics_frame
		monster.global_position = start
		monster.path = PackedVector2Array()
		monster.path_index = 0
		monster.repath_cooldown = 0.0
		monster.path_stuck_elapsed = 0.0
		var anchor: Vector2 = start
		var still: int = 0
		for step: int in 1800:
			if step % 60 == 59: await physics_frame
			monster.repath_cooldown = maxf(0.0, monster.repath_cooldown - 1.0 / 60.0)
			monster._move_toward(goal, 1.0 / 60.0)
			if monster.global_position.distance_to(goal) <= 24.0: break
			if monster.global_position.distance_to(anchor) > 2.0:
				anchor = monster.global_position
				still = 0
			else: still += 1
			if still >= 240:
				result.halted += 1
				var origin: Vector2 = Vector2(field.coordinates.origin)
				var next: Vector2 = monster.path[monster.path_index] if monster.path_index < monster.path.size() else goal
				if result.examples.size() < 6: result.examples.append({"at":str(field.coordinates.world_to_grid(monster.global_position) + origin), "next":str(field.coordinates.world_to_grid(next) + origin), "line":field.line_clear(monster.global_position, next), "left":monster.path.size() - monster.path_index, "size":monster.path.size()})
				break
	return result

## A monster whose strikes belong to the 523 host combat, in reach of the
## player but behind a corner: how many of 20 start walking within 2 s.
func monster_in_reach(rect: Rect2i, monster: TwilightMonster) -> Dictionary:
	var field: Object = world.field_map
	var service: Object = world.patch523_npc_spells.get("service") if world.patch523_npc_spells.get("service") != null else monster._patch523_service()
	if service == null: return {}
	var random := RandomNumberGenerator.new()
	random.seed = 31 + rect.position.x
	var result: Dictionary = {"owned":false, "cases":0, "stood":0, "beyond_chase":0}
	var before: bool = service.host_enabled
	service.host_enabled = true
	result.owned = service.owns_actor(monster)
	for attempt: int in 4000:
		if int(result.cases) >= 20: break
		var a := Vector2(random.randf_range(rect.position.x, rect.end.x), random.randf_range(rect.position.y, rect.end.y))
		var start: Vector2 = field.coordinates.to_world(a)
		var foe: Vector2 = field.coordinates.to_world(a + Vector2(random.randf_range(-3, 3), random.randf_range(-3, 3)))
		if not body_fits(start) or not body_fits(foe) or start.distance_to(foe) > monster.current_attack_range() or start.distance_to(foe) < 40.0: continue
		if world._has_line_of_sight_world(start, foe) or world.find_world_path(start, foe).is_empty(): continue
		# Beyond the chase's own bounded search (a long wall between them) the
		# monster has no route to walk; such pairs are counted apart.
		field.path_search_limit_override = TwilightMonster.PATH_SEARCH_NODES
		var chase: PackedVector2Array = world.find_world_path(start, foe)
		field.path_search_limit_override = -1
		if chase.is_empty():
			result.beyond_chase += 1
			continue
		result.cases += 1
		await physics_frame
		world.player.global_position = foe
		monster.global_position = start
		monster.home_position = start
		monster.path = PackedVector2Array()
		monster.repath_cooldown = 0.0
		# This loop does not advance the motion clock: no strike left from before.
		monster.motion.cancel_attack()
		monster.sight_clock = 0.0
		monster.sight_cached = false
		monster.returning_home = false
		monster.aggro_remaining = 10.0
		monster.attack_cooldown = 0.0
		for step: int in 60: monster._tick_ai(1.0 / 30.0)
		if monster.global_position.distance_to(start) < 4.0:
			result.stood += 1
	service.host_enabled = before
	return result

func body_fits(point: Vector2) -> bool:
	return world.field_map.walkable(point) and not world.field_map.is_safe(point)

func duel(random: RandomNumberGenerator, rect: Rect2i, monster: TwilightMonster, turn: int) -> Dictionary:
	var only: String = option("only", "")
	var field: Object = world.field_map
	var p: TwilightPlayer = world.player
	var reach: int = world._current_attack_range_cells()
	var start: Vector2
	var foe: Vector2
	var found: bool = false
	for attempt: int in 4000:
		var a := Vector2i(random.randi_range(rect.position.x, rect.end.x - 1), random.randi_range(rect.position.y, rect.end.y - 1))
		var spread: int = mini(9, reach + 2)
		var b := a + Vector2i(random.randi_range(-spread, spread), random.randi_range(-spread, spread))
		if a == b: continue
		start = field.coordinates.to_world(Vector2(a) + Vector2(random.randf_range(-0.45, 0.45), random.randf_range(-0.45, 0.45)))
		foe = field.coordinates.to_world(Vector2(b) + Vector2(random.randf_range(-0.45, 0.45), random.randf_range(-0.45, 0.45)))
		if not body_fits(start) or not body_fits(foe) or start.distance_to(foe) < 36.0: continue
		if not blocked_near(field.world_to_cell(start), 1) and not blocked_near(field.world_to_cell(foe), 1): continue
		if world.find_world_path(start, foe).is_empty(): continue
		found = true
		break
	if not found: return {}
	if not only.is_empty() and str(turn) not in only.split(","): return {}
	p.set_auto_enabled(false)
	world._clear_combat_actions()
	p.clear_click_path()
	p.global_position = start
	p.velocity = Vector2.ZERO
	monster.global_position = foe
	monster.home_position = foe
	monster.hp = monster.max_hp
	monster.aggro_remaining = 0.0
	monster.returning_home = false
	monster.path = PackedVector2Array()
	monster.velocity = Vector2.ZERO
	world.auto_target = null
	world.selected_monster = null
	world.auto_target_failed_paths.clear()
	world.auto_target_stuck_until.clear()
	world.auto_target_next_search_ms = 0
	world.skill_cooldowns.clear()
	await physics_frame
	var row: Dictionary = {"dist":start.distance_to(foe), "cells":world._weapon_cell_distance(monster), "sight":world._has_line_of_sight_world(start, foe), "back_sight":world._has_line_of_sight_world(foe, start), "line":field.line_clear(start, foe)}
	watched.clear()
	var casts_before: Dictionary = casts.duplicate()
	var landed_before: int = landed
	p.set_auto_enabled(true)
	var outcome: Dictionary = await observe(DUEL_SECONDS, true, landed_before)
	row.merge(outcome)
	for key: String in casts:
		if int(casts[key]) != int(casts_before.get(key, 0)): row[key] = int(casts[key]) - int(casts_before.get(key, 0))
	if float(row.still) >= STALL_SECONDS or not bool(row.hit):
		row["end"] = {"player":[p.global_position, field.world_to_cell(p.global_position)], "monster":[monster.global_position, field.world_to_cell(monster.global_position), monster.path.size() - monster.path_index, monster.aggro_remaining > 0.0],
			"cells":world._weapon_cell_distance(monster), "sight":world._has_line_of_sight_world(p.global_position, monster.global_position), "target":is_instance_valid(world.auto_target), "path":p.click_path.size() - p.path_index, "stuck":world.auto_stuck_time,
			"failed":world.auto_target_failed_paths.size(), "excluded":world.auto_target_stuck_until.size(), "candidates":world.auto_search_candidates.size(), "roam":p.auto_roaming_navigation, "detour":p.has_active_obstacle_detour(), "timer":world.auto_attack_timer, "in_range":world._target_in_current_weapon_range(monster), "message":world.hud.message_label.text}
	p.set_auto_enabled(false)
	return row

## AUTO is on and the player tapped a monster no route leads to; the rest of
## the population is untouched.
## A monster in a closed pocket. `tapped`: the player chose it, AUTO keeps it
## and says why it stands. Otherwise it is AUTO's own target, which it leaves.
func chosen_unreachable(rect: Rect2i, turn: int, tapped: bool) -> Dictionary:
	var field: Object = world.field_map
	var p: TwilightPlayer = world.player
	var random := RandomNumberGenerator.new()
	random.seed = 9000 + turn + rect.position.x
	var monster: TwilightMonster = null
	for node: Node in world.monsters_root.get_children():
		if live(node) and not node.is_boss: monster = node; break
	if monster == null: return {}
	var landing: Vector2 = p.global_position
	var again: Array[Vector2] = []
	for attempt: int in 3000:
		var a := Vector2(random.randf_range(rect.position.x, rect.end.x), random.randf_range(rect.position.y, rect.end.y))
		var start: Vector2 = field.coordinates.to_world(a)
		var foe: Vector2 = field.coordinates.to_world(a + Vector2(random.randf_range(-9, 9), random.randf_range(-9, 9)))
		if not again.is_empty():
			start = again[0]
			foe = again[1]
		if not body_fits(start) or not body_fits(foe) or world._has_line_of_sight_world(start, foe) or not world.find_world_path(start, foe).is_empty(): continue
		# The monster stands in a closed pocket, never the player.
		if world.find_world_path(landing, start).is_empty(): continue
		p.set_auto_enabled(false)
		world._clear_combat_actions()
		p.global_position = start
		monster.global_position = foe
		monster.home_position = foe
		monster.set_physics_process(false)
		# Not seen by a camera still on its way here: that pick would be let go.
		p.camera.reset_smoothing()
		await physics_frame
		await process_frame
		p.set_auto_enabled(true)
		if tapped: world.world_interactions.select_monster(monster)
		else: world.auto_target = monster
		var began: int = Time.get_ticks_msec()
		var before: int = landed
		hunted_ids = {}
		chosen_one = monster if tapped else null
		chosen_id = monster.get_instance_id()
		released = {}
		var row: Dictionary = await observe(20.0, false, landed)
		chosen_one = null
		if not released.is_empty() and not released.on_screen and off_screen_runs < OFF_SCREEN_RETRIES:
			# Walked out of view (a side step): the player's pick is let go
			# there by rule, so this run says nothing about an unreachable one.
			# Same place again; it must still have hunted nobody else.
			off_screen_runs += 1
			again = [start, foe]
			print("AUTO_HUNT_OBSTACLE_OFF_SCREEN ", JSON.stringify(released))
			check(released.others == 0, "AUTO hunts nobody else before the pick leaves the screen %s" % str(released))
			p.set_auto_enabled(false)
			world.world_interactions.clear_selection()
			if is_instance_valid(monster): monster.set_physics_process(true)
			p.global_position = landing
			await physics_frame
			if not live(monster):
				monster = await first_monster(600)
				if not check(monster != null, "another monster after one left the screen"): return {}
			continue
		row["landed"] = landed - before
		row["others_hunted"] = hunted_ids.keys().filter(func(id: int) -> bool: return id != monster.get_instance_id()).size()
		# AUTO may look at the same monster again once its exclusion ends, which can
		# be the very moment the time is up: hunting another one is leaving it.
		row["left"] = world.auto_target != monster or (not tapped and int(row.others_hunted) > 0)
		row["told"] = int(world._auto_stall_watch._noticed_ms) >= began
		row["still_chosen"] = world.world_interactions.primary_monster() == monster
		p.set_auto_enabled(false)
		world.world_interactions.clear_selection()
		if is_instance_valid(monster): monster.set_physics_process(true)
		return row
	check(again.is_empty(), "the place is tried again after a pick left the screen")
	return {}

## A tapped monster, and what was true when it stopped being the player's pick.
const OFF_SCREEN_RETRIES: int = 6
var chosen_one: TwilightMonster = null
var chosen_id: int = 0
var released: Dictionary = {}
var off_screen_runs: int = 0

## Measured here, not asked of the rule under test.
func on_screen(monster: TwilightMonster) -> bool:
	var foot: Vector2 = root.get_canvas_transform() * monster.global_position
	return Rect2(Vector2.ZERO, root.get_visible_rect().size).intersects(Rect2(foot - Vector2(20, 56), Vector2(40, 56)))

func watch_choice() -> bool:
	if chosen_one == null or world.world_interactions.primary_monster() == chosen_one: return false
	var there: bool = live(chosen_one)
	var p: TwilightPlayer = world.player
	print("AUTO_HUNT_OBSTACLE_RELEASED ", JSON.stringify({"player":str(p.global_position), "monster":str(chosen_one.global_position) if there else "", "loot":str(world.loot_pickup.get("mode")), "path_end":str(p.click_path[-1]) if not p.click_path.is_empty() else "", "path_left":p.click_path.size() - p.path_index, "roam":p.auto_roaming_navigation, "bound":restraint(), "on_screen":there and on_screen(chosen_one)}))
	released = {"on_screen":there and on_screen(chosen_one), "gone":not there, "others":hunted_ids.keys().filter(func(id: int) -> bool: return id != chosen_id).size()}
	return true

## Instance ids AUTO aimed at while observe() ran.
var hunted_ids: Dictionary[int, bool] = {}

## What a monster's original spell forbids the player now ("" = nothing). Such a
## player cannot act (BuffClass 11131 of the field boss NpcClass 407: 3 to 8 s), so that time is not
## AUTO standing beside an obstacle: it restarts the stall clock, and the report
## says how many frames and which BuffClass it was.
var restrained: Dictionary = {}

func restraint() -> String:
	var p: TwilightPlayer = world.player
	if p.is_stunned(): return "stunned"
	if p.is_feared(): return "feared"
	if p.is_held(): return "held"
	for field: String in ["CannotAttack", "CannotMove"]:
		if world.patch523_npc_spells.blocks(field): return field
	return ""

## Runs play; returns the longest time without movement or a landed attack.
func observe(seconds: float, until_hit: bool, landed_before: int) -> Dictionary:
	var p: TwilightPlayer = world.player
	var began: int = Time.get_ticks_msec()
	var anchor: Vector2 = p.global_position
	var since: int = began
	var seen: int = landed_before
	var longest: float = 0.0
	var stalls: int = 0
	var stalled: bool = false
	var stalled_seconds: float = 0.0
	var frames: int = 0
	var auto_usec: Array = []
	var first: float = -1.0
	while Time.get_ticks_msec() - began < int(seconds * 1000.0):
		world.hp = world.max_hp
		world.mp = maxi(int(world.mp), 200)
		await process_frame
		frames += 1
		if watch_choice(): break
		if not until_hit and live(world.auto_target) and world.auto_target.hp > KILL_ASSIST_HP: world.auto_target.hp = KILL_ASSIST_HP
		auto_usec.append(int(FRAME_HITCH._sections.get("auto_hunt", 0)))
		watch_attacks()
		if live(world.auto_target): hunted_ids[world.auto_target.get_instance_id()] = true
		if tracing and frames % 6 == 0: trace()
		var now: int = Time.get_ticks_msec()
		var bound: String = restraint()
		if not bound.is_empty():
			var cause: String = "%s %s" % [bound, world.patch523_npc_spells.player_buffs.keys()]
			restrained[cause] = int(restrained.get(cause, 0)) + 1
		var idle_on_purpose: bool = str(world.loot_pickup.get("mode")) == "auto" or not bound.is_empty()
		if p.global_position.distance_to(anchor) > STALL_DISTANCE or landed != seen or idle_on_purpose:
			if landed != seen and first < 0.0: first = (now - began) / 1000.0
			if stalled: stalled_seconds += (now - since) / 1000.0
			anchor = p.global_position
			since = now
			seen = landed
			stalled = false
		var still: float = (now - since) / 1000.0
		longest = maxf(longest, still)
		if still >= STALL_SECONDS and not stalled:
			stalled = true
			stalls += 1
			if not until_hit: note_stall()
		if until_hit and landed >= landed_before + DUEL_HITS: break
	if stalled: stalled_seconds += (Time.get_ticks_msec() - since) / 1000.0
	auto_usec.sort()
	var total: int = 0
	for value: int in auto_usec: total += value
	return {"hit":landed > landed_before, "first":first, "still":snappedf(longest, 0.01), "stalls":stalls, "stalled_seconds":snappedf(stalled_seconds, 0.01), "frames":frames,
		"auto_mean_usec":snappedf(float(total) / maxi(1, frames), 0.1), "auto_p99_usec":auto_usec[int(auto_usec.size() * 0.99)] if not auto_usec.is_empty() else 0, "auto_max_usec":auto_usec[-1] if not auto_usec.is_empty() else 0}

## --stall-trace: the values each step of the decision used, ten times a second.
func trace() -> void:
	var p: TwilightPlayer = world.player
	var t: Variant = world.auto_target
	var next: Vector2 = p.click_path[p.path_index] if p.path_index < p.click_path.size() else Vector2.INF
	var touching: Array = []
	for i: int in p.get_slide_collision_count():
		var body: Object = p.get_slide_collision(i).get_collider()
		touching.append(str(body.get("monster_name")) if body is TwilightMonster else str(body))
	var source: Vector2i = world.field_map.coordinates.origin
	print("TRACE ", JSON.stringify({"t":Time.get_ticks_msec() % 1000000, "p":world.field_map.coordinates.world_to_grid(p.global_position) - Vector2(source), "v":p.velocity, "next":world.field_map.coordinates.world_to_grid(next) - Vector2(source) if next.is_finite() else null, "left":p.click_path.size() - p.path_index,
		"clear":world.field_map.line_clear(p.global_position, next) if next.is_finite() else null, "resume":p.can_resume_pursuit(next) if next.is_finite() else null, "detour":p.has_active_obstacle_detour(), "roam":p.auto_roaming_navigation, "manual":p.manual_navigation,
		"locked":p.movement_locked, "held":p.is_held(), "blocked":p.source_523_movement_blocked, "touch":touching, "stuck":snappedf(world.auto_stuck_time, 0.01), "repath":snappedf(world.auto_repath_timer, 0.01),
		"m":world.field_map.coordinates.world_to_grid(t.global_position) - Vector2(source) if live(t) else null, "id":t.get_instance_id() % 10000 if live(t) else 0, "sight":world._has_line_of_sight_world(p.global_position, t.global_position) if live(t) else null, "in_range":world._target_in_current_weapon_range(t) if live(t) else null,
		"work":not world._auto_pursuit_work.is_empty(), "candidates":world.auto_search_candidates.size(), "failed":world.auto_target_failed_paths.size(), "excluded":world.auto_target_stuck_until.size(), "pending":not world.pending_attack.is_empty(), "loot":str(world.loot_pickup.get("mode"))}))

func note_stall() -> void:
	var p: TwilightPlayer = world.player
	var t: Variant = world.auto_target
	var near: int = world._reachable_target_candidates(INF, true, true).size()
	trace()
	print("AUTO_HUNT_OBSTACLE_STALL ", JSON.stringify({"dead":world.death_recovery.blocked(), "hp":world.hp, "auto":p.auto_enabled, "stunned":p.is_stunned(), "bound":restraint(), "npc":world.world_interactions.primary_is_npc(), "selected":world.world_interactions.selections.size(), "pointer":world.world_interactions.pointer, "refused":world._player_attack_refused(t, world._current_attack_kind(), true) if live(t) else false, "player":str(world.field_map.world_to_cell(p.global_position) + world.field_map.coordinates.origin), "target":live(t), "candidates_near":near,
		"cells":world._weapon_cell_distance(t) if live(t) else -1, "sight":world._has_line_of_sight_world(p.global_position, t.global_position) if live(t) else false,
		"path":p.click_path.size() - p.path_index, "roam":p.auto_roaming_navigation, "searching":world.auto_search_candidates.size(), "failed":world.auto_target_failed_paths.size(), "excluded":world.auto_target_stuck_until.size(), "message":world.hud.message_label.text, "pending":world.pending_attack.size(), "timer":world.auto_attack_timer, "loot":str(world.loot_pickup.get("mode"))}))

func enter(rect: Rect2i) -> bool:
	var spot: Vector2i = rect.get_center()
	var around: Dictionary = world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2(spot)), 24)
	if bool(around.get("ok", false)): spot = around.source_cell
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel","LandCondition","CompetitionDungeonLand","NoSpell"]
	var entered: Dictionary = await world.content523_enter_land_loading(4, [spot.x - 1, spot.y - 1, spot.x + 1, spot.y + 1], waive, {})
	if not bool(entered.get("ok", false)):
		print("AUTO_HUNT_OBSTACLE_ENTER ", spot, " ", entered)
		return false
	for i: int in 240:
		world.hp = world.max_hp
		await process_frame
	return true

## The first walking field monster, waited for up to `frames` frames.
func first_monster(frames: int) -> TwilightMonster:
	for frame: int in frames:
		for node: Node in world.monsters_root.get_children():
			if live(node) and not node.is_boss and not node.source_host_stationary and not node.walkless_body(): return node
		await process_frame
	return null

func _run() -> void:
	Engine.max_fps = 60
	var given: bool = false
	for value: String in OS.get_cmdline_user_args(): given = given or value.begins_with("--source523-pack=")
	var report: Dictionary = {}
	if given: report = await play()
	report["restrained_frames"] = restrained
	if given: check(not world.death_recovery.blocked(), "the hunting character lived to the end")
	print("AUTO_HUNT_OBSTACLE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "report":report}, given, "AUTO beside original obstacles on actual Main")))
	target_probe.free()
	if is_instance_valid(world): world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func play() -> Dictionary:
	preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 30: await process_frame
	var jobs: PackedStringArray = option("jobs", "기사,요정,마법사").split(",")
	if not check(QA.enter_game(world, jobs[0]), "game entered"): return {}
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000.0
	preload("res://tests/weightless_bag.gd").apply(world)
	for i: int in 120: await process_frame
	var flights := Flights.new()
	flights.probe = self
	flights.name = "CombatFlightsProbe"
	flights.original_visuals_only = true
	world.combat_flights.queue_free()
	world.combat_flights = flights
	world.add_child(flights)
	var chosen: Array = areas(int(option("areas", "3")))
	print("AUTO_HUNT_OBSTACLE_AREAS ", chosen)
	check(not chosen.is_empty(), "hunting territories with obstacles")
	for value: String in OS.get_cmdline_user_args(): tracing = tracing or value == "--stall-trace"
	var pick: String = option("pick", "")
	if not pick.is_empty():
		var picked: Array = []
		for index: String in pick.split(","): picked.append(chosen[int(index)])
		chosen = picked
	var duels: int = int(option("duels", "4"))
	var hunt: float = float(option("hunt", "0"))
	var report: Dictionary = {}
	for job: String in jobs:
		check(QA.enter_game(world, job), job + " entered")
		equip(job)
		for index: int in chosen.size():
			var rect: Rect2i = chosen[index][1]
			if not check(await enter(rect), "arrived in territory %d" % index): continue
			var key: String = job + "|" + str(rect.position)
			casts = {}
			if job == jobs[0]:
				report["geometry|" + key] = [geometry(rect, 1), geometry(rect, 6)]
				print("AUTO_HUNT_OBSTACLE_GEOMETRY ", key, " ", JSON.stringify(report["geometry|" + key]))
			# A cold first visit still loads its monsters' pictures.
			var arrival: Vector2 = world.player.global_position
			var waited: int = Time.get_ticks_msec()
			var present: bool = await first_monster(1800) != null
			print("AUTO_HUNT_OBSTACLE_PRESENT ", key, " ", present, " ", Time.get_ticks_msec() - waited, " ms")
			var routes: int = int(option("walk", "80"))
			if routes > 0:
				var away := Node2D.new()
				world.add_child(away)
				away.process_mode = Node.PROCESS_MODE_DISABLED
				world.field_population.set_process(false)
				world.original_population.set_process(false)
				world.player.set_physics_process(false)
				for node: Node in world.monsters_root.get_children(): node.reparent(away, true)
				away.position = Vector2(0, 1.0e6)
				report["walk|" + key] = await walk_routes(rect, routes)
				print("AUTO_HUNT_OBSTACLE_WALK ", key, " ", JSON.stringify(report["walk|" + key]))
				world.player.global_position = world.field_map.coordinates.to_world(Vector2(rect.position) + Vector2(-40, -40))
				var walker: TwilightMonster = null
				for node: Node in away.get_children():
					if live(node) and not node.is_boss and not node.source_host_stationary and not node.walkless_body(): walker = node; break
				if walker != null:
					walker.reparent(world.monsters_root, true)
					walker.set_physics_process(false)
					report["monster_walk|" + key] = await monster_routes(rect, routes, walker)
					print("AUTO_HUNT_OBSTACLE_MONSTER_WALK ", key, " ", JSON.stringify(report["monster_walk|" + key]))
					report["monster_reach|" + key] = await monster_in_reach(rect, walker)
					print("AUTO_HUNT_OBSTACLE_MONSTER_REACH ", key, " ", JSON.stringify(report["monster_reach|" + key]))
					walker.queue_free()
				# Give the field its monsters and its population back: the hunt
				# and the duels below need them.
				away.position = Vector2.ZERO
				for node: Node in away.get_children(): node.reparent(world.monsters_root, true)
				world.field_population.set_process(true)
				world.original_population.set_process(true)
				# The monster stage parked the player 40 cells away.
				world.player.global_position = arrival
				world.player.set_physics_process(true)
				away.queue_free()
			for turn: int in int(option("chosen", "1")):
				for tapped: bool in [true, false]:
					# 아이템 우선 획득 Off: floor items wait while there is a target. The
					# walk to one lets the pick go by rule, from the same place every time.
					check(PREFS.store(PREFS.LOOT_FIRST_KEY, false), "floor items wait")
					var row: Dictionary = await chosen_unreachable(rect, turn, tapped)
					check(PREFS.store(PREFS.LOOT_FIRST_KEY, true), "floor items first again")
					if row.is_empty(): continue
					var kind: String = "chosen|" if tapped else "own|"
					var total: Dictionary = report.get_or_add(kind + key, {"runs":0, "stalls":0, "stalled_seconds":0.0, "landed":0, "others_hunted":0, "kept":0, "left":0, "told":0})
					total.runs += 1
					total.stalls += int(row.stalls)
					total.stalled_seconds += float(row.stalled_seconds)
					total.landed += int(row.landed)
					total.others_hunted += int(row.others_hunted)
					total.kept += int(row.still_chosen)
					total.left += int(row.left)
					total.told += int(row.told)
					print("AUTO_HUNT_OBSTACLE_CHOSEN ", kind, key, " ", JSON.stringify(row))
			casts = {}
			if hunt > 0.0:
				landed = 0
				var at: PackedStringArray = option("at", "").split(",")
				if at.size() == 2: world.player.global_position = world.field_map.coordinates.to_world(Vector2(float(at[0]), float(at[1])))
				world.player.set_auto_enabled(true)
				var hunted: Dictionary = await observe(hunt, false, 0)
				world.player.set_auto_enabled(false)
				hunted["casts"] = casts.duplicate()
				report["hunt|" + key] = hunted
				print("AUTO_HUNT_OBSTACLE_HUNT ", key, " ", JSON.stringify(hunted))
				casts = {}
			if duels <= 0: continue
			var monster: TwilightMonster = await first_monster(600)
			if not check(monster != null, key + ": a field monster"): continue
			# The rest of the population waits outside the scene.
			var paused := Node2D.new()
			world.add_child(paused)
			paused.hide()
			paused.process_mode = Node.PROCESS_MODE_DISABLED
			world.field_population.set_process(false)
			world.original_population.set_process(false)
			for node: Node in world.monsters_root.get_children():
				if node != monster: node.reparent(paused, true)
			var random := RandomNumberGenerator.new()
			random.seed = hash(str(rect))
			var summary: Dictionary = {"duels":0, "stalls":0, "no_hit":0, "monster":monster.monster_name, "aggressive":bool(monster.ai.get("aggressive", true)), "rule":monster.source_action_contract_required}
			for turn: int in duels:
				if not is_instance_valid(monster) or monster.dead: break
				monster.max_hp = 1000000000
				monster.hp = monster.max_hp
				var row: Dictionary = await duel(random, rect, monster, turn)
				if row.is_empty(): continue
				summary.duels += 1
				if float(row.still) >= STALL_SECONDS: summary.stalls += 1
				if not bool(row.hit): summary.no_hit += 1
				if row.has("end"): print("AUTO_HUNT_OBSTACLE_DUEL ", key, " #", turn, " ", JSON.stringify(row))
			summary["casts"] = casts.duplicate()
			report["duel|" + key] = summary
			print("AUTO_HUNT_OBSTACLE_SUMMARY ", key, " ", JSON.stringify(summary))
			if is_instance_valid(monster): monster.queue_free()
			for node: Node in paused.get_children(): node.queue_free()
			paused.queue_free()
			world.field_population.set_process(true)
			world.original_population.set_process(true)
	if "--stall-report-only" not in OS.get_cmdline_user_args(): judge(report)
	return report

## The bounds of play. Player walks, casts and strikes are exact; a monster
## chase may still end on its bounded search (an empty route, "left" 0).
func judge(report: Dictionary) -> void:
	for key: String in report:
		var row: Variant = report[key]
		match key.get_slice("|", 0):
			"geometry":
				for reach: Dictionary in row: check(int(reach.flight_stopped) == 0 and int(reach.one_way) == 0 and int(reach.in_sight) > 0, key + ": the sight gate and the flight agree " + str(reach))
			"walk": check(int(row.routes) > 0 and int(row.halted) == 0, key + ": every route is walked to its end " + str(row.halted))
			"monster_walk": check(int(row.routes) > 0 and row.examples.all(func(e: Dictionary) -> bool: return int(e.left) == 0), key + ": no monster stands before an open step")
			"monster_reach": check(row.is_empty() or int(row.stood) * 5 <= int(row.cases), key + ": monsters in reach without sight walk %s" % str(row))
			"chosen": check(int(row.others_hunted) == 0 and int(row.kept) == int(row.runs) and int(row.told) == int(row.runs), key + ": AUTO keeps the player's unreachable choice and says so %s" % str(row))
			"own": check(int(row.left) == int(row.runs) and float(row.stalled_seconds) <= 5.0 * float(row.runs), key + ": AUTO leaves its own unreachable target %s" % str(row))
			"duel": check(int(row.casts.get("flight_obstructed", 0)) * 4 <= int(row.duels) and int(row.no_hit) * 2 <= int(row.duels), key + ": duels end in hits %s" % str(row))
			"hunt": check(float(row.still) < 10.0, key + ": no standing hunter %.1f s" % float(row.still))
