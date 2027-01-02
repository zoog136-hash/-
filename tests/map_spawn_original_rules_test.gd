extends SceneTree
## Map, safe zone and spawn rules read from the original 523 tables (audit
## ORIGINAL_GAP_AUDIT_20261210 "맵·안전지대·스폰" (a)).
## Always (no pack): the pure rules with fixture rows.
## With --source523-pack=<root>: actual Main on the 523 field checks the live
## actors, the village region, the death restart, MaxLevel teleports and the
## boss list against the original rows.
const TENDENCY = preload("res://scripts/monsters/npc_tendency523.gd")
const TIME_POOL = preload("res://scripts/maps/current523_map_time_pool.gd")
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const CONTROLLER = preload("res://scripts/maps/current523_aden_play_controller.gd")
const RULES = preload("res://scripts/death/source_rules.gd")
const TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class FakeCatalog extends RefCounted:
	var conditions: Dictionary = {}
	func pack_conditions(pack_id: int) -> Dictionary: return conditions.get(pack_id, {})

class FakeWorld extends RefCounted:
	var active_item_buffs: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_SPAWN_ORIGINAL_RULES_FAIL: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

## KST wall time -> unix seconds (KST = UTC+9).
static func kst(year: int, month: int, day: int, hour: int, minute: int) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year":year,"month":month,"day":day,"hour":hour,"minute":minute,"second":0})) - 9 * 3600

func synthetic() -> void:
	# NpcClass.Tendency: only 2 attacks first.
	check(TENDENCY.aggressive(2) and not TENDENCY.aggressive(3) and not TENDENCY.aggressive(1) and not TENDENCY.aggressive(5) and not TENDENCY.aggressive(null), "Tendency 2 alone is 선공")
	# Land time pools: the Daily period turns at 05:00 KST, WeeklyWed on Wednesday.
	var before: int = kst(2026, 12, 9, 4, 59) * 1000
	var after: int = kst(2026, 12, 9, 5, 1) * 1000
	check(TIME_POOL.reset_period(1, after) == TIME_POOL.reset_period(1, before) + 1, "Daily (1) turns at 05:00 KST")
	check(TIME_POOL.reset_period(11, kst(2026, 12, 9, 5, 1) * 1000) == TIME_POOL.reset_period(11, kst(2026, 12, 8, 12, 0) * 1000) + 1, "WeeklyWed (11) turns on Wednesday 05:00 KST")
	check(TIME_POOL.reset_period(52, after) == -1, "Specific (52) never resets")
	var group: Dictionary = {"ID":41,"DescID":1,"ContentsResetScheduleTypeID":1,"TimeLimit":18000,"MaxRechargeTime":25200,"StartDateTimeID":0,"EndDateTimeID":0,"ServiceTypeID":13}
	var state: Dictionary = {"scopes":{"s":{"groups":{"41":{"source_group":group,"initial_ms":18000000,"remaining_ms":5,"period":TIME_POOL.reset_period(1, before)}}}}}
	TIME_POOL._reset_periods(state, before)
	check(int(state.scopes.s.groups["41"].remaining_ms) == 5, "no refill inside the same period")
	TIME_POOL._reset_periods(state, after)
	check(int(state.scopes.s.groups["41"].remaining_ms) == 18000000, "a new Daily period refills TimeLimit")
	state.scopes.s.groups["41"].remaining_ms = 20000000
	TIME_POOL._reset_periods(state, after + 86400000)
	check(int(state.scopes.s.groups["41"].remaining_ms) == 20000000, "recharged time above TimeLimit is kept on reset")
	var legacy: Dictionary = {"scopes":{"s":{"groups":{"41":{"source_group":group,"initial_ms":18000000,"remaining_ms":0}}}}}
	TIME_POOL._reset_periods(legacy, after)
	check(int(legacy.scopes.s.groups["41"].remaining_ms) == 0 and legacy.scopes.s.groups["41"].has("period"), "a group stored before resets starts its period without a refill")
	# Weekly spawn windows: WeekTypeID 1 = Sunday; 2 = Monday.
	var windows: Array = [[2, 18 * 60, 15]]
	check(SPAWNS.seconds_until_open(windows, kst(2026, 12, 7, 18, 5)) == 0, "Monday 18:00 +15 min window is open at 18:05 KST (2026-12-07 is a Monday)")
	check(SPAWNS.seconds_until_open(windows, kst(2026, 12, 7, 17, 0)) == 3600, "an hour before the window opens")
	check(SPAWNS.seconds_until_open([[1, 0, 9930]], kst(2026, 12, 12, 23, 0)) > 0 and SPAWNS.seconds_until_open([[1, 0, 9930]], kst(2026, 12, 13, 1, 0)) == 0, "a Sunday window opens on Sunday, not Saturday")
	var catalog := FakeCatalog.new()
	catalog.conditions = {
		1:{"NpcSpawnPackSchedulePeriod":[{"NpcSpawnPackID":1,"WeeklyOpenTimeGroupID":991,"NaturallyDisappear":true}],"weekly":{"entities":[{"WeekTypeID":2,"Hours":18,"Minutes":0,"DurationMinutes":15,"ServiceRegionCode":"KR"}]}},
		2:{"NpcSpawnPackSchedulePeriod":[{"NpcSpawnPackID":2,"WeeklyOpenTimeGroupID":0,"NaturallyDisappear":false}],"weekly":{"entities":[]}},
		3:{"NpcSpawnPackSchedulePeriod":[{"NpcSpawnPackID":3,"WeeklyOpenTimeGroupID":991,"NaturallyDisappear":false}],"DaynightSpawnPack":[{"NpcSpawnPackID":3}],"weekly":{"entities":[{"WeekTypeID":2,"Hours":18,"Minutes":0,"DurationMinutes":15,"ServiceRegionCode":"KR"}]}}}
	var weekly: Dictionary = SPAWNS.weekly_schedule(catalog, 1)
	check(weekly.get("windows") == [[2, 1080, 15]] and weekly.get("disappear") == true, "a weekly pack gets its KR window and NaturallyDisappear: " + str(weekly))
	check(SPAWNS.weekly_schedule(catalog, 2).is_empty() and SPAWNS.weekly_schedule(catalog, 3).is_empty(), "group 0 packs and a day/night pack with a schedule stay held")
	catalog.conditions[4] = {"DaynightSpawnPack":[{"NpcSpawnPackID":4}]}
	var daily: Dictionary = SPAWNS.weekly_schedule(catalog, 4)
	check(not daily.is_empty() and daily.get("disappear") == false and range(0, 7 * 24).all(func(hour: int) -> bool: return SPAWNS.seconds_until_open(daily.windows, kst(2026, 12, 7, 0, 0) + hour * 3600) == 0), "a pack held only by day/night is open at every hour of the week")
	for hour: int in 24:
		check(FORMS.is_night(kst(2026, 12, 7, hour, 0)) == (hour < 6 or hour >= 18), "night is 18:00-06:00 KST: %d" % hour)
	check(FORMS.is_night(kst(2026, 12, 7, 5, 59)) and not FORMS.is_night(kst(2026, 12, 7, 17, 59)), "to the minute")
	catalog.conditions[4]["WorldBossRaidView"] = [{"NpcSpawnPackID":4}]
	check(SPAWNS.weekly_schedule(catalog, 4).is_empty(), "a world boss pack stays held")
	check(SPAWNS.local_server_set({52:true}, 0) and SPAWNS.local_server_set({52:true}, 52) and not SPAWNS.local_server_set({52:true}, 53), "a server set spawns when it names the KR world 1 profile")
	# RemoveBuffOnLeave ends that BuffClass only.
	var fake := FakeWorld.new()
	fake.active_item_buffs = {"a":{"source_buff_class":{"ID":52084}}, "b":{"source_buff_class":{"ID":7}}, "c":{"group":"x"}}
	check(CONTROLLER.remove_buffs_on_leave(fake, [52084]) == 1 and fake.active_item_buffs.keys() == ["b", "c"], "RemoveBuffOnLeave removes only that BuffClass")
	for declaration: String in ["NoTeleport", "NeverTeleport", "CannotEscape"]:
		check(declaration in CONTROLLER.TELEPORT_AREA_WAIVE, "normal travel waives " + declaration)
	# Death constants fall back to the local policy without original rows.
	check(RULES.constant(-1, 77) == 77, "a missing ConstantData row keeps the fallback")

func with_pack() -> void:
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world), "actual Main startup")
	await QA.wait_for_aden_source(self, world)
	if not check(world.current523_aden_source_active(), "523 field opened"):
		world.queue_free()
		return
	for _i: int in 240: await process_frame
	# Original constants.
	check(RULES.constant(51742, -1) == 55 and RULES.constant(52691, -1) == 50 and RULES.constant(11071, -1) == 30, "DeadRestartHP 55, MaxDeathAttribute 50, NoDeathPenaltyLevel 30")
	# Actual Monster.setup of admitted field records: an actor attacks first
	# exactly when its NpcClass.Tendency is 2.
	var compared: int = 0
	var mismatched: Array = []
	var by_tendency: Dictionary = {}
	for kind: String in world.field_population.record_kinds():
		var value: Variant = world.field_population.record_of(kind)
		if compared >= 40: break
		if not value is Dictionary or int(value.get("source_m_npc_id", 0)) <= 0: continue
		var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(monster)
		if not monster.setup((value as Dictionary).duplicate(true), world.player, world, null) or not is_instance_valid(monster):
			await process_frame
			continue
		var tendency: int = int(SOURCE.row("NpcClass", monster.source_m_npc_id).get("Tendency", -1))
		by_tendency[tendency] = int(by_tendency.get(tendency, 0)) + 1
		compared += 1
		if bool(monster.ai.get("aggressive", true)) != TENDENCY.aggressive(tendency): mismatched.append(monster.source_m_npc_id)
		monster.free()
	evidence["tendency"] = {"compared":compared, "mismatched":mismatched, "by_tendency":by_tendency}
	check(compared > 0 and mismatched.is_empty(), "actual 523 monsters follow NpcClass.Tendency: " + str(evidence.tendency))
	# The village is a safe region for the HUD.
	var village: Vector2 = world.field_map.coordinates.to_world(Vector2(CONTROLLER.village_source_position()[0], CONTROLLER.village_source_position()[1])) if world.field_map.has_method("is_safe") else Vector2.INF
	check(village.is_finite() and world.field_map.is_safe(village) and str(world.field_map.region_at(village).type) == "safe", "the start village reads as a safe region")
	# The boss list is UIBossNpcClass.
	var oman: int = -1
	for row: Dictionary in SOURCE.rows("UIBossNpcClass"):
		if str(SOURCE.row("NpcClass", int(row.NpcClassID)).get("Name", "")).begins_with("[오만보스][1층]"): oman = int(row.NpcClassID); break
	check(oman > 0 and SPAWNS.ui_boss(oman) and SPAWNS.spawn_boss(SOURCE.row("NpcClass", oman), {}), "an unlabelled original boss (오만의 탑 1층) spawns as a boss: %d" % oman)
	# MaxLevel prerequisites are judged, never a "미지원" lock. (The 8 original
	# MaxLevel LandTeleport rows belong to no UIMapArea today; competition
	# dungeons judge theirs in competition_dungeon523._levels.)
	var locked_by_max: Array = []
	for row: Dictionary in TELEPORT.destinations():
		for id: Variant in row.unsupported_prerequisites:
			if int(SOURCE.row("Prerequisite", int(id)).get("PrerequisiteTypeID", 0)) == TELEPORT.MAX_LEVEL_TYPE: locked_by_max.append(row.id)
	evidence["destinations"] = TELEPORT.destinations().size()
	check(locked_by_max.is_empty(), "no map destination is locked by an unjudged MaxLevel: " + str(locked_by_max))
	var forest := TELEPORT.destination("m523area:10042")
	check(int(forest.get("land_teleport_id", 0)) == 15741 and forest.get("unsupported_prerequisites") == [],
		"the hidden forest's bag pass does not lock map travel")
	# Death restarts in the restart village with DeadRestartHP.
	var service: RefCounted = world.death_recovery
	var away: Vector2 = Vector2.INF
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for _attempt: int in 80:
		var landing: Vector2 = world.field_map.random_landing(rng, world.player.global_position, 600.0, 4000.0)
		if landing.is_finite() and not world.field_map.is_safe(landing): away = landing; break
	if check(away.is_finite(), "a field point outside the villages"):
		world.player.global_position = away
		world.hp = 0
		service.popup_delay_override = 0.0
		service.begin_death("map_spawn_original_rules_test")
		for _i: int in 30: await process_frame
		var result: Dictionary = service.resurrect()
		# Read at once: village regeneration adds HP on later frames.
		evidence["restart"] = {"result":result, "position":world.player.global_position, "hp":world.hp, "max":world._effective_max_hp()}
		check(result.get("ok", false) and world.field_map.is_safe(world.player.global_position), "death restarts in a restart village: " + str(result))
		check(absi(int(evidence.restart.hp) - int(int(evidence.restart.max) * 0.55)) <= 1, "restart HP is DeadRestartHP 55%%: %d / %d" % [int(evidence.restart.hp), int(evidence.restart.max)])
	world.queue_free()
	await process_frame

func _run() -> void:
	synthetic()
	var skipped: bool = _pack_root().is_empty()
	if not skipped: await with_pack()
	print("MAP_SPAWN_ORIGINAL_RULES_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"pack_part":"run" if not skipped else "skipped"}))
	quit(0 if failures.is_empty() else 1)
