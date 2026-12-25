extends SceneTree
## AUTO picks what it can reach, on actual Main with the pack: at a wall of the
## 글루디오 field (user reports "자동 사냥 중 장애물이 있으면 타격이 안 됨") the
## nearest monster stood 5 cells off behind the wall, 132 steps to walk round, and
## AUTO walked away for it past a monster in plain sight. The original terrain and
## the sight, range and walk rules are used as they are; only the two monsters
## are placed (fixtures).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HERO := Vector2i(34253, 32326)
const BEHIND := Vector2i(34258, 32333)
const JOBS := ["요정", "기사", "마법사"]
var world: TwilightWorld
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_TARGET_BEHIND_WALL_FAIL ", label)
	return ok

func run() -> void:
	var given: bool = false
	for value: String in OS.get_cmdline_user_args(): given = given or value.begins_with("--source523-pack=")
	var ran: bool = given and not PRESENCE.SOURCE.not_installed()
	if ran:
		for job: String in JOBS: await play(job)
	print("AUTO_TARGET_BEHIND_WALL_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "the original terrain")))
	quit(0 if failures.is_empty() else 1)

func point(cell: Vector2i) -> Vector2: return world.field_map.coordinates.to_world(Vector2(cell))

func put(monster: TwilightMonster, at: Vector2) -> void:
	monster.global_position = at
	monster.home_position = at
	monster.max_hp = 100000000
	monster.hp = monster.max_hp
	monster.aggro_remaining = 0.0
	monster.set_physics_process(false)

func steps(from: Vector2, to: Vector2) -> int:
	var cells: int = 0
	var last: Vector2i = world.field_map.world_to_cell(from)
	for corner: Vector2 in world.find_world_path(from, to):
		var next: Vector2i = world.field_map.world_to_cell(corner)
		cells += maxi(absi(next.x - last.x), absi(next.y - last.y))
		last = next
	return cells

## A free cell `near`..`far` from the hero, farther off than `beyond`, in walking
## sight.
func open_spot(hero: Vector2, near: int, far: int, beyond: float) -> Vector2:
	var middle: Vector2i = world.field_map.world_to_cell(hero)
	for radius: int in range(near, far + 1):
		for y: int in range(-radius, radius + 1):
			for x: int in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius: continue
				var at: Vector2 = world.field_map.cell_to_world(middle + Vector2i(x, y))
				if hero.distance_to(at) > beyond and world._is_walkable_world(at) and world.field_map.point_clear(at) and world._has_line_of_sight_world(hero, at): return at
	return Vector2.INF

## The walled monster alone, a cell to and fro each second: the way round goes on,
## without another wait at every step of it.
func wandering(job: String, hero: Vector2, walled: TwilightMonster, seen: TwilightMonster) -> void:
	var next: Vector2 = Vector2.INF
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var at: Vector2 = point(BEHIND + offset)
		if world._is_walkable_world(at) and world.field_map.point_clear(at) and steps(hero, at) > 60: next = at; break
	if not check(next.is_finite(), job + ": a second cell behind the wall"): return
	world.player.set_auto_enabled(false)
	world._clear_combat_actions()
	world.player.global_position = hero
	world.player.camera.reset_smoothing()
	put(walled, point(BEHIND))
	put(seen, hero + Vector2(0, 1.0e6))
	world.auto_far.reset()
	await physics_frame
	world.player.set_auto_enabled(true)
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 15000 and world.auto_target != walled:
		world.hp = world.max_hp
		await process_frame
	if not check(world.auto_target == walled, job + ": the way round to one that wanders"): return
	began = Time.get_ticks_msec()
	var kept: int = 0
	var frames: int = 0
	while Time.get_ticks_msec() - began < 10000:
		walled.global_position = next if int((Time.get_ticks_msec() - began) / 1000) % 2 == 1 else point(BEHIND)
		world.hp = world.max_hp
		await process_frame
		frames += 1
		if world.auto_target == walled: kept += 1
	evidence[job + " wandering"] = snappedf(float(kept) / maxi(1, frames), 0.01)
	print("AUTO_TARGET_BEHIND_WALL ", job, " wandering, kept ", evidence[job + " wandering"], " left ", steps(world.player.global_position, walled.global_position))
	check(kept * 10 >= frames * 8, "%s: the way round goes on (%d of %d frames)" % [job, kept, frames])

## Nobody near: of two farther off, the one a wall hides is not run to first,
## and is walked to when it is alone.
func far_off(job: String, hero: Vector2, walled: TwilightMonster, seen: TwilightMonster) -> void:
	var middle: Vector2i = world.field_map.world_to_cell(hero)
	var hidden: Vector2 = Vector2.INF
	var free: Vector2 = Vector2.INF
	for radius: int in range(11, 19):
		for y: int in range(-radius, radius + 1, 2):
			for x: int in range(-radius, radius + 1, 2):
				if maxi(absi(x), absi(y)) < radius - 1: continue
				var at: Vector2 = world.field_map.cell_to_world(middle + Vector2i(x, y))
				if (hidden.is_finite() and (free.is_finite() or hero.distance_to(at) <= hero.distance_to(hidden) + 20.0)) or not world._is_walkable_world(at) or not world.field_map.point_clear(at) or world.field_map.is_safe(at) or world._near_auto_target(world._world_to_cell(hero), at): continue
				var way: int = steps(hero, at)
				if not hidden.is_finite():
					if way > 60: hidden = at
				elif way > 0 and way <= 20: free = at
	if not check(hidden.is_finite() and free.is_finite(), job + ": places farther off"): return
	for alone: bool in [false, true]:
		world.player.set_auto_enabled(false)
		world._clear_combat_actions()
		world.player.global_position = hero
		world.player.camera.reset_smoothing()
		put(walled, hidden)
		put(seen, free if not alone else hero + Vector2(0, 1.0e6))
		world.auto_far.reset() # The fixture's own removals are remembered as closed.
		await physics_frame
		world.player.set_auto_enabled(true)
		var began: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 20000 and not is_instance_valid(world.auto_target):
			world.hp = world.max_hp
			await process_frame
		var label: String = job + (" far, alone" if alone else " far")
		evidence[label] = {"seconds":snappedf((Time.get_ticks_msec() - began) / 1000.0, 0.1), "walled":world.auto_target == walled, "seen":world.auto_target == seen}
		print("AUTO_TARGET_BEHIND_WALL ", label, " ", evidence[label])
		check(world.auto_target == (walled if alone else seen), label + ": %s" % str(evidence[label]))

func play(job: String) -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, job), job + ": Main entered"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000.0
		await hunt(job)
	world.queue_free()
	for i: int in 3: await process_frame

func hunt(job: String) -> void:
	world.level = 90
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand", "NoSpell"]
	var entered: Dictionary = await world.content523_enter_land_loading(4, [HERO.x, HERO.y, HERO.x, HERO.y], waive, {})
	if not check(entered.get("ok", false), job + ": at the wall %s" % str(entered)): return
	var two: Array[TwilightMonster] = []
	for frame: int in 900:
		await process_frame
		two.assign(world.monsters_root.get_children().filter(func(node: Node) -> bool: return node is TwilightMonster and not node.dead and not node.is_boss and node.permits_auto_selection()))
		if two.size() >= 2: break
	if not check(two.size() >= 2, job + ": two field monsters"): return
	world.field_population.set_process(false)
	world.original_population.set_process(false)
	for node: Node in world.monsters_root.get_children():
		if not node in two.slice(0, 2): node.queue_free()
	await process_frame
	var hero: Vector2 = point(HERO)
	var walled: TwilightMonster = two[0]
	var seen: TwilightMonster = two[1]
	var open: Vector2 = open_spot(hero, 7, 9, hero.distance_to(point(BEHIND)) + 20.0)
	if not check(open.is_finite(), job + ": open ground in sight"): return
	put(walled, point(BEHIND))
	put(seen, open)
	var round_way: int = steps(hero, walled.global_position)
	check(round_way > 60 and not world._has_line_of_sight_world(hero, walled.global_position) and hero.distance_to(walled.global_position) < hero.distance_to(open), "%s: the nearest one is behind the wall, %d steps away" % [job, round_way])
	# Both there from the start; then the one in sight turns up on the way round.
	for late: bool in [false, true]:
		var label: String = job + (" on the way round" if late else " from the start")
		world.player.set_auto_enabled(false)
		world._clear_combat_actions()
		world.player.global_position = hero
		world.player.camera.reset_smoothing()
		put(walled, point(BEHIND))
		put(seen, open)
		if late: put(seen, hero + Vector2(0, 1.0e6))
		await physics_frame
		world.player.set_auto_enabled(true)
		if late:
			# The search farther off comes first (AUTO_DETOUR_WAIT_MS), roaming on.
			var alone: int = Time.get_ticks_msec()
			while Time.get_ticks_msec() - alone < 15000:
				world.hp = world.max_hp
				await process_frame
				if world.auto_target == walled and world.player.path_index < world.player.click_path.size(): break
			print("AUTO_TARGET_BEHIND_WALL ", label, " alone for ", Time.get_ticks_msec() - alone, " ms")
			check(world.auto_target == walled and not world.player.click_path.is_empty(), label + ": with nobody else the way round is walked")
			var here: Vector2 = open_spot(world.player.global_position, 4, 9, 0.0)
			check(here.is_finite(), label + ": open ground beside the way")
			put(seen, here if here.is_finite() else open)
		var hits: int = seen.damage_hit_count
		var turns: int = 0
		var was: TwilightMonster = world.auto_target
		var began: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 15000 and seen.damage_hit_count == hits:
			world.hp = world.max_hp
			world.mp = maxi(int(world.mp), 200)
			await process_frame
			if is_instance_valid(world.auto_target) and world.auto_target != was:
				was = world.auto_target
				turns += 1
		evidence[label] = {"round_way":round_way, "seconds":snappedf((Time.get_ticks_msec() - began) / 1000.0, 0.1), "hit":seen.damage_hit_count > hits, "at_walled":world.auto_target == walled, "turns":turns}
		print("AUTO_TARGET_BEHIND_WALL ", label, " ", evidence[label])
		check(turns <= 1, "%s: one turn to it, not to and fro: %d" % [label, turns])
		check(seen.damage_hit_count > hits, label + ": the one in sight is hit, not the one behind the wall %s" % str(evidence[label]))
		# The walled one is nearer all the while: it does not draw AUTO off.
		var away: int = 0
		began = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 8000:
			world.hp = world.max_hp
			world.mp = maxi(int(world.mp), 200)
			await process_frame
			if world.auto_target != seen: away += 1
		check(away == 0, "%s: the fight goes on, %d frames away from it" % [label, away])
	await wandering(job, hero, walled, seen)
	await far_off(job, hero, walled, seen)
	world.player.set_auto_enabled(false)
