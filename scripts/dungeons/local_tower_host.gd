extends RefCounted
## Explicit TWILIGHT adaptation. No M523 map, server or season is impersonated.
const CLOCK := "twilight-local-kst05-v1"
const DAILY = preload("res://scripts/quests/quest_service.gd")

const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
## Source tag of the local objective drop. world._source_dungeon_pickup counts
## it by this tag and the run id, never by its name.
const SOURCE_TAG := "twilight_local_dungeon"
## Tests only: {GoalClassID: name} in place of the original lookup (core
## fixtures have no original definitions). Null in the game.
static var test_names: Variant = null

## The player-visible name of an ItemCollect goal's objective drop: the goal
## item's (TrialTowerGoal -> Goal.GoalClassID, ItemClass 135434) original
## Korean name, read from the original tables by the same rule the native
## record of that ItemClass uses (DescData_Korean of IdentifiedDescID, else
## DescID; source523_item_identity.original_name). Empty when the original row
## is not installed or is a TestItem: no TWILIGHT wording or invented name
## stands in for it.
static func goal_item_name(goal_id: int) -> String:
	if test_names is Dictionary: return str((test_names as Dictionary).get(goal_id, ""))
	return IDENTITY.original_name(goal_id)

## The local stack's definition. It has no ItemClass identity of its own: the
## native record of the same item is keyed "<name> · 원본#<ID>", so this plain
## name is a separate local stack that never merges with the native item.
static func objective_definition(name: String) -> Dictionary:
	return {"name":name,"type":"재료","slot":"material","grade":"일반","weight":0,"stackable":true,"droppable":false,"sellable":false,"source":SOURCE_TAG}

## One floor drop of `goal_id` for `run_id`; declared_goal_id is the pickup
## event's item id.
static func objective_record(name: String, run_id: String, goal_id: int) -> Dictionary:
	var record: Dictionary = objective_definition(name)
	record["dungeon_run_id"] = run_id
	record["declared_goal_id"] = goal_id
	return record

## One definition per distinct original ItemCollect goal item of the Tower.
static func install_definition(world: Node) -> void:
	var seen: Dictionary = {}
	for stage: Dictionary in world.source_dungeons.data.get("tower", []):
		for goal: Dictionary in stage.get("goals", []):
			if goal.get("type") != "ItemCollect": continue
			var goal_id: int = int(goal.row.GoalClassID)
			if seen.has(goal_id): continue
			seen[goal_id] = true
			var name: String = goal_item_name(goal_id)
			if name.is_empty() or not world._find_catalog_item_record(name).is_empty(): continue
			world.item_db.append(objective_definition(name))

static func settings(state: Dictionary) -> Dictionary:
	return state.get("local_settings",{"enabled":true,"time_scale":1})

static func cycle(state: Dictionary, now: int) -> int:
	return maxi(int(state.get("local_day",0)),DAILY.korean_daily_key(now))

static func context(world: Node, stage_id: int) -> Dictionary:
	var state: Dictionary = world.source_dungeon_runs.state
	if not settings(state).enabled or not is_instance_valid(world.field_map) or not is_instance_valid(world.player): return {}
	var stage: Dictionary = world.source_dungeons.stage("tower",stage_id)
	if stage.is_empty(): return {}
	var run: Dictionary = state.active
	var now := int(Time.get_unix_time_from_system())
	var in_run: bool = not run.is_empty() and run.get("host_kind","") == "twilight_local" and run.status == "active"
	var open: bool = not world.local_dungeon_failure_pending and (not in_run or now < int(run.local_deadline))
	return {"host_kind":"twilight_local","source_sha256":world.DUNGEON_RUNS.SOURCE_SHA,"stage_id":stage_id,"hard":bool(stage.stage.IsHard),"land_id":int(stage.place.land.ID),"map_id":world.active_map_id,"stage_access":open,"cycle":int(run.cycle) if in_run else cycle(state,now),"clock_contract":CLOCK,"combat_open":open,"completion_allowed":open,"completion_reward_ids":world.DUNGEON_RUNS._reward_ids(stage.normal_rewards),"immediate_reward_ids":world.DUNGEON_RUNS._reward_ids(stage.immediate_rewards),"local_deadline":now+int(stage.stage.TimeLimit)*int(settings(state).time_scale)}

static func kill(world: Node, monster: Node, run: Dictionary) -> void:
	if run.map_id != world.active_map_id or run.status != "active": return
	if context(world,int(run.stage_id)).get("combat_open",false) != true: return
	var stage: Dictionary = world.source_dungeons.stage("tower",int(run.stage_id))
	if stage.type == "BreakThrough" and not monster.is_boss: return
	for goal: Dictionary in stage.goals:
		if goal.type == "ItemCollect":
			# Own adaptation: one tagged objective drop per ordinary monster life.
			# It must pass the actual floor pickup path and is never Item327824.
			var name: String = goal_item_name(int(goal.row.GoalClassID))
			if name.is_empty(): return
			var record: Dictionary = objective_record(name,str(run.id),int(goal.row.GoalClassID))
			world.ground_loot.spawn(record.name,monster.global_position,1,"",{"item_record":record})
			return
	world._queue_dungeon_event("kill",world.local_dungeon_session_id+":"+str(monster.get_instance_id())+":"+str(monster.life_id),0)

static func tick(world: Node) -> void:
	var run: Dictionary = world.source_dungeon_runs.state.active
	if run.is_empty() or run.get("host_kind","") != "twilight_local" or run.status != "active": return
	if world.local_dungeon_failure_pending or int(Time.get_unix_time_from_system()) >= int(run.local_deadline) or str(run.map_id) != world.active_map_id:
		world.local_dungeon_failure_pending = true
		var result: Dictionary = world.source_dungeon_runs.fail_run()
		if result.get("ok",false):
			world.local_dungeon_failure_pending = false
			world.hud.show_message("현재 지역 도전 종료 · 입장 비용 미환급")
		else: world.hud.show_message(str(result.get("reason","도전 종료 저장 실패")))
