extends SceneTree
## Auto-hunt profile on the actual Main with the installed original 523 pack
## (2026-12-07 "자동사냥 AI 좀더 최적화").
##
## Boots Main on the original 523 Land, enters the game, moves the player to
## the densest live monster cluster, turns AUTO on through the HUD button and
## lets the real frame loop hunt for PROFILE_SECONDS (60 fps cap, monsters and
## the player under their own physics). Measured per frame from the frame
## hitch log (the phone's own section timers): the "auto_hunt" section and its
## auto.* stages. Behaviour counters: kills, targets abandoned alive, stuck
## episodes (a live out-of-reach target and no progress for 3 s), idle frames
## (no target while a selectable monster is within the AUTO radius) and the
## re-target delay after a target dies.
## Without --source523-pack it reports skipped. Desktop CPU numbers, not a
## phone measurement.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PROFILE_SECONDS: float = 45.0
const EXTRA_ACTORS: int = 36
const KILL_ASSIST_HP: int = 60
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_HUNT_PROFILE_CHECK_FAILED: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

## Optional longer window for before/after comparisons: --profile-seconds=N.
func _profile_seconds() -> float:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--profile-seconds="): return maxf(5.0, value.trim_prefix("--profile-seconds=").to_float())
	return PROFILE_SECONDS

func _wait_for(condition: Callable, frames: int) -> bool:
	for _frame: int in frames:
		if condition.call(): return true
		await process_frame
	return condition.call()

func _live(m: Node) -> bool:
	return m is TwilightMonster and is_instance_valid(m) and not m.dead and not m.is_queued_for_deletion()

func _densest_spot() -> Dictionary:
	var best: Dictionary = {}
	var radius: float = float(world.AUTO_TARGET_SEARCH_RADIUS_CELLS) * 0.8
	var actors: Array = world.monsters_root.get_children().filter(func(m: Node) -> bool: return _live(m) and m.permits_auto_selection())
	for actor: TwilightMonster in actors:
		var cell: Vector2i = world._world_to_cell(actor.global_position)
		var count: int = 0
		for other: TwilightMonster in actors:
			var offset: Vector2i = (world._world_to_cell(other.global_position) - cell).abs()
			if maxi(offset.x, offset.y) <= radius: count += 1
		if count > int(best.get("count", 0)): best = {"count": count, "actor": actor, "cell": cell}
	return best

func _stand_near(cell: Vector2i) -> bool:
	var field: Object = world.field_map
	for r: int in range(0, 12):
		for dx: int in range(-r, r + 1):
			for dy: int in [-r, r]:
				for c: Vector2i in [cell + Vector2i(dx, dy), cell + Vector2i(dy, dx)]:
					var p: Vector2 = field.cell_to_world(c)
					if field.walkable(p) and field.point_clear(p, 4.0) and not field.is_safe(p):
						world.player.global_position = p
						world.player.clear_click_path()
						world.combat_generation += 1
						return true
	return false

func _stats(values: Array) -> Dictionary:
	if values.is_empty(): return {}
	var sorted: Array = values.duplicate()
	sorted.sort()
	var total: float = 0.0
	for v: float in sorted: total += v
	return {"mean_ms": snappedf(total / sorted.size(), 0.001), "p50_ms": snappedf(sorted[sorted.size() / 2], 0.001),
		"p95_ms": snappedf(sorted[int(sorted.size() * 0.95)], 0.001), "p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.001),
		"max_ms": snappedf(sorted[-1], 0.001), "frames": sorted.size()}

func profile() -> Dictionary:
	var report: Dictionary = {}
	var p: TwilightPlayer = world.player
	var auto_ms: Array = []
	var world_ms: Array = []
	var details: Dictionary = {}
	# Per-event cost from the FRAME_HITCH detail rows (a frame with n events
	# adds its per-call mean n times): the kill handler and the ground pickup.
	var event_ms: Dictionary = {}
	var pickup_frames: Array = []
	var save_ms: Array = []
	var kills: int = 0
	var abandoned_alive: int = 0
	var stuck_episodes: int = 0
	var idle_frames: int = 0
	var loot_frames: int = 0
	var samples: Array = []
	var wait_reasons: Dictionary = {}
	var target_frames: int = 0
	var retarget_frames: Array = []
	var waiting_since: int = -1
	var previous_target: TwilightMonster = null
	var progress_at: Vector2 = p.global_position
	var progress_clock: float = 0.0
	var in_stuck: bool = false
	var frames: int = 0
	var start: int = Time.get_ticks_msec()
	var died: Dictionary = {}
	var pickups_before: int = int(world.loot_pickup.get("scan_count"))
	var gold_before: int = int(world.gold)
	var seconds: float = _profile_seconds()
	while Time.get_ticks_msec() - start < int(seconds * 1000.0):
		# Keep the hunter alive; the profile measures the hunt, not survival.
		world.hp = world.max_hp
		world.mp = maxi(int(world.mp), 200)
		await process_frame
		frames += 1
		var sections: Dictionary = FRAME_HITCH._sections
		auto_ms.append(float(sections.get("auto_hunt", 0)) / 1000.0)
		world_ms.append(float(sections.get("world", 0)) / 1000.0)
		if int(sections.get("save", 0)) > 0: save_ms.append(float(sections.get("save", 0)) / 1000.0)
		if FRAME_HITCH._details.has("loot.pickup") and pickup_frames.size() < 12:
			var dump: Dictionary = {}
			for key: String in FRAME_HITCH._details:
				if key.begins_with("loot.") or key.begins_with("save."): dump[key] = snappedf(float(FRAME_HITCH._details[key][0]) / 1000.0, 0.01)
			pickup_frames.append(dump)
		for key: String in FRAME_HITCH._details:
			if not (key.begins_with("auto.") or key.begins_with("loot.") or key.begins_with("save.") or key.begins_with("kill.") or key.begins_with("drop.") or key.begins_with("events.") or key.begins_with("event_ui.") or key.begins_with("unconfirmed.")): continue
			var row: Array = FRAME_HITCH._details[key]
			if int(row[1]) > 0 and not key.begins_with("auto."):
				if not event_ms.has(key): event_ms[key] = []
				for call_index: int in int(row[1]): event_ms[key].append(float(row[0]) / float(row[1]) / 1000.0)
			if not details.has(key): details[key] = [0, 0, 0]
			details[key][0] += int(row[0]); details[key][1] += int(row[1]); details[key][2] = maxi(int(details[key][2]), int(row[2]))
		var target: TwilightMonster = world.auto_target if _live(world.auto_target) else null
		# Kill assist: a starter character needs ~25 s per field monster here
		# (AC/HP); a chosen target is left KILL_ASSIST_HP so the profile covers
		# many acquisitions, routes, kills and pickups instead of one fight.
		if target != null and target.hp > KILL_ASSIST_HP: target.hp = KILL_ASSIST_HP
		if previous_target != null and target != previous_target:
			if is_instance_valid(previous_target) and previous_target.dead:
				if not died.has(previous_target.get_instance_id()): kills += 1
				died[previous_target.get_instance_id()] = true
				waiting_since = frames
			elif _live(previous_target):
				abandoned_alive += 1
		var looting: bool = str(world.loot_pickup.get("mode")) == "auto"
		if looting:
			loot_frames += 1
			if waiting_since >= 0: waiting_since += 1
		if target == null and waiting_since >= 0 and not looting:
			# Why the hunter has no target yet after a kill.
			var why: String = "pending_attack" if not world.pending_attack.is_empty() else ("searching" if not world.auto_search_candidates.is_empty() else ("none_in_auto_radius" if world._reachable_target_candidates(INF, true, true).is_empty() else "candidates_not_taken"))
			wait_reasons[why] = int(wait_reasons.get(why, 0)) + 1
		if target != null:
			target_frames += 1
			if waiting_since >= 0:
				retarget_frames.append(frames - waiting_since)
				waiting_since = -1
		elif not looting and world._reachable_target_candidates(INF, true, true).size() > 0 and world.pending_attack.is_empty():
			idle_frames += 1
		previous_target = target
		if frames % 120 == 0 and samples.size() < 30:
			samples.append({"f":frames, "target":target.monster_name if target != null else "", "hp":target.hp if target != null else -1,
				"dist":snappedf(p.global_position.distance_to(target.global_position), 0.1) if target != null else -1.0,
				"in_range":world._target_in_current_weapon_range(target) if target != null else false,
				"sight":world._has_line_of_sight_world(p.global_position, target.global_position) if target != null else false,
				"path":p.click_path.size() - p.path_index, "pending":not world.pending_attack.is_empty(), "atk_timer":snappedf(world.auto_attack_timer, 0.01), "player":[snappedf(p.global_position.x, 0.1), snappedf(p.global_position.y, 0.1)]})
		# Stuck: a live target out of reach and the player not moving on.
		var dt: float = 1.0 / 60.0
		if target != null and not world._target_in_current_weapon_range(target) and world.pending_attack.is_empty():
			if p.global_position.distance_to(progress_at) > 8.0:
				progress_at = p.global_position
				progress_clock = 0.0
				in_stuck = false
			else:
				progress_clock += dt
				if progress_clock >= 3.0 and not in_stuck:
					in_stuck = true
					stuck_episodes += 1
		else:
			progress_at = p.global_position
			progress_clock = 0.0
			in_stuck = false
	var detail_out: Dictionary = {}
	for key: String in details:
		detail_out[key] = {"ms_per_frame": snappedf(float(details[key][0]) / 1000.0 / frames, 0.0001), "calls": details[key][1], "max_ms": snappedf(float(details[key][2]) / 1000.0, 0.001)}
	var event_stages: Dictionary = {}
	for key: String in event_ms:
		var row: Dictionary = _stats(event_ms[key])
		event_stages[key] = {"n": row.frames, "p50_ms": row.p50_ms, "p95_ms": row.p95_ms, "max_ms": row.max_ms}
	report = {"seconds": seconds, "event_stages": event_stages, "pickup_frames": pickup_frames, "frames": frames, "auto_hunt": _stats(auto_ms), "world_process": _stats(world_ms), "auto_stages": detail_out,
		"event_costs": {"kill": _stats(event_ms.get("kill.total", [])), "pickup": _stats(event_ms.get("loot.pickup", [])), "save_commit_frame": _stats(save_ms)},
		"kills": kills, "abandoned_alive_targets": abandoned_alive, "stuck_episodes": stuck_episodes, "idle_frames_with_candidates": idle_frames,
		"target_frames": target_frames, "retarget_frames": _stats(retarget_frames.map(func(v: int) -> float: return float(v))),
		"loot_scans": int(world.loot_pickup.get("scan_count")) - pickups_before, "loot_walk_frames": loot_frames, "retarget_wait_reasons": wait_reasons, "samples": samples, "gold_gained": int(world.gold) - gold_before,
		"monsters_alive_end": world.monsters_root.get_children().filter(func(m: Node) -> bool: return _live(m)).size()}
	return report

func real_main(base: String) -> Dictionary:
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		check(read.ok, "installed pack descriptor")
		if read.ok: PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var opened: bool = await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500)
	if not check(opened, "523 play mode active: " + str(world.get("current523_aden_play_problem"))): return {}
	check(QA.enter_game(world), "class chosen (game entered)")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 120: await process_frame
	var gained: int = maxi(int(world.level), 60) - int(world.level)
	world.level += gained
	# The HP this level really has (45 a level, _check_level_up), refilled from
	# here on: the hunter waits among the monsters while the field fills. It
	# died there and the whole profile measured a dead hunter (2026-12-24:
	# 2,677 frames without a target, 0 kills, passed).
	world.max_hp += 45 * gained
	var refill: Callable = func() -> void:
		if is_instance_valid(world): world.hp = world.max_hp
	process_frame.connect(refill)
	physics_frame.connect(refill)
	world.save_timer = -100000.0
	# The phone's save mode (headless runs default to a synchronous save per
	# request): play saves ride the deferred window and are written by the
	# background worker; the frame that commits one is measured as "save".
	world.deferred_save_enabled = true
	world.background_save_enabled = true
	world.background_transactions_enabled = true
	# Go to the source territory with the most normal spawn slots and let the
	# population fill it (the start position is a town).
	var by_rect: Dictionary = {}
	for population: Node in [world.field_population, world.original_population]:
		if not is_instance_valid(population): continue
		for slot: Dictionary in population.get("slots"):
			var region: Dictionary = slot.region
			if not region.get("source_rect") is Rect2i or str(region.get("mode", "")) == "boss": continue
			var rect: Rect2i = region.source_rect
			if rect.get_area() > 6000: continue
			by_rect[rect] = int(by_rect.get(rect, 0)) + 1
	var busiest: Rect2i
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest, 0)): busiest = rect
	check(busiest.has_area(), "a source territory with spawn slots: %d territories" % by_rect.size())
	if busiest.has_area():
		check(_stand_near(busiest.get_center() - world.field_map.coordinates.origin), "moved into the busiest territory")
		print("AUTO_HUNT_PROFILE_TERRITORY ", busiest, " slots=", by_rect[busiest])
	# Busy field: the territory's own normal regions get EXTRA_ACTORS more
	# slots, spawned through the population's own _spawn_slot (roster,
	# admission, original body, placement inside the territory).
	var population: Node = world.field_population
	var regions: Array = []
	for slot: Dictionary in population.slots:
		if slot.region.get("source_rect") == busiest and str(slot.region.get("mode", "")) != "boss" and not regions.has(slot.region): regions.append(slot.region)
	var extra: Array = []
	for index: int in EXTRA_ACTORS:
		if regions.is_empty(): break
		var slot: Dictionary = {"region":regions[index % regions.size()], "index":index, "slot_id":population.slots.size(), "monster":null, "remaining":0.0, "has_spawned":false}
		population.slots.append(slot)
		extra.append(slot)
	for frame: int in 1800:
		var pending: int = 0
		for slot: Dictionary in extra:
			if is_instance_valid(slot.monster): continue
			pending += 1
			slot.erase("patch523_spawn_hold")
			slot.erase("retry_queued")
			slot.remaining = 0.0
			population._spawn_slot(slot)
			break
		if pending == 0: break
		await process_frame
	print("AUTO_HUNT_PROFILE_EXTRA ", extra.filter(func(slot: Dictionary) -> bool: return is_instance_valid(slot.monster)).size(), "/", extra.size())
	var spot: Dictionary = {}
	for attempt: int in 30:
		spot = _densest_spot()
		if int(spot.get("count", 0)) >= 6: break
		for i: int in 30: await process_frame
	check(int(spot.get("count", 0)) >= 3, "busy field found (%d monsters in one AUTO radius)" % int(spot.get("count", 0)))
	if spot.is_empty() or not _stand_near(spot.cell): return {"error": "no busy spot"}
	for i: int in 30: await process_frame
	var button: Node = world.hud.find_child("AutoHunt", true, false)
	if button is BaseButton: (button as BaseButton).pressed.emit()
	if not world.player.auto_enabled: world.player.set_auto_enabled(true)
	check(world.player.auto_enabled, "AUTO on")
	var result: Dictionary = await profile()
	check(not world.death_recovery.blocked(), "the hunter lived through the profile")
	result["land"] = world.field_map.native_land.get("ID") if world.field_map.get("native_land") is Dictionary else -1
	result["spot_monsters"] = int(spot.count)
	result["monsters_total"] = world.monsters_root.get_child_count()
	return result

func _run() -> void:
	Engine.max_fps = 60
	var base: String = _pack_root()
	var report: Dictionary = {"skipped": base.is_empty()}
	if not base.is_empty():
		report.merge(await real_main(base), true)
		if is_instance_valid(world): world.queue_free()
		for i: int in 5: await process_frame
	print("AUTO_HUNT_PROFILE_RESULT " + JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "report": report}, not base.is_empty(), "Aden auto-hunt profile on actual Main")))
	quit(0 if failures.is_empty() else 1)
