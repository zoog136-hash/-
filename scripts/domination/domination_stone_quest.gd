extends RefCounted
## Progress and reward of the accepted weekly 지배석 퀘스트, separate from the
## startup model producers (as domination_stone_dismantle.gd). Every quest has
## one original goal of one of three types: LastAttackNpcGroupKill (the player's
## own last hit on a NpcGroup member), NpcGroupKill (such a kill, as every
## rewarded kill) and LandStay (whole minutes alive on that Land). The reward
## is the quest's original items.
##
## The count lives in the saved `accepted` entry of domination_stone_runtime
## beside its floor, slot and quest: progress, seconds (of the running minute)
## and claimed; done marks a met goal. An entry saved before them reads as 0.
## When the week turns the runtime drops the entry, but keeps a done one whose
## reward was not taken as `carried` until the next turn.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const GOAL_KILL: int = 72
const GOAL_LAST_HIT: int = 574
const GOAL_STAY: int = 863
static var _goals: Dictionary = {}
static var _members: Dictionary = {}
static var _clock: float = 0.0
static var _ready_for: Dictionary = {}

static func progress(runtime: Object) -> int:
	return maxi(0,int(runtime.state.accepted.get("progress",0)))

static func claimed(runtime: Object) -> bool:
	return int(runtime.state.accepted.get("claimed",0)) != 0

static func accepted(runtime: Object) -> Dictionary:
	return _quest(runtime,runtime.state.accepted)

static func _quest(runtime: Object, entry: Dictionary) -> Dictionary:
	if entry.is_empty(): return {}
	for group: Dictionary in runtime.contract().get("quest_groups",{}).values():
		for quest: Dictionary in group.quests:
			if int(quest.quest_id) == int(entry.quest_id): return quest
	return {}

## Turns the week. An entry saved before `done` was kept is marked first.
static func turn_week(runtime: Object) -> void:
	if not runtime.save_blocked and done(runtime): runtime.state.accepted["done"] = 1
	runtime._roll_week()

## Last week's quest whose reward still waits ({} without one).
static func carried(runtime: Object) -> Dictionary:
	turn_week(runtime)
	return _quest(runtime,runtime.state.carried)

## {type, class_id, amount} of the accepted quest's goal ({} without one).
static func goal(runtime: Object) -> Dictionary:
	var id: int = int(runtime.state.accepted.get("quest_id",0))
	if id <= 0: return {}
	if not _goals.has(id):
		if DEF.not_installed(): return {}
		var links: Array[Dictionary] = DEF.rows_matching("QuestGoal","QuestID",{id:true})
		var row: Dictionary = DEF.row("Goal",int(links[0].GoalID)) if links.size() == 1 else {}
		_goals[id] = {"type":int(row.GoalTypeID),"class_id":int(row.GoalClassID),"amount":int(row.Amount)} if not row.is_empty() else {}
	return _goals[id]

## The quest's name from its own row: runtime.contract() reads every stone table
## (about half a second on the PC) and must not load at the last kill.
static func title(runtime: Object) -> String:
	var view: Dictionary = DEF.row("QuestView",int(runtime.state.accepted.get("quest_id",0)))
	return str(DEF.row("DescData_Korean",int(view.get("TitleDescID",0))).get("Description","")).strip_edges()

static func done(runtime: Object) -> bool:
	var target: Dictionary = goal(runtime)
	return not target.is_empty() and progress(runtime) >= int(target.amount)

## NpcClassIDs of a NpcGroup (rows of every server only).
static func members(group: int) -> Dictionary:
	if not _members.has(group):
		_members[group] = {}
		for row: Dictionary in DEF.rows_matching("NpcClassForNpcGroup","NpcGroupID",{group:true}):
			if int(row.get("ServerLimitSetID",-1)) == 0: _members[group][int(row.NpcClassID)] = true
	return _members[group]

static func record_kill(runtime: Object, npc_class_id: int, last_hit: bool) -> void:
	if (runtime.state.accepted as Dictionary).is_empty() or runtime.save_blocked or claimed(runtime): return
	var target: Dictionary = goal(runtime)
	var type: int = int(target.get("type",0))
	if type != GOAL_KILL and not (type == GOAL_LAST_HIT and last_hit): return
	if members(int(target.class_id)).has(npc_class_id): _add(runtime,target)

## Once a frame: a second alive on the goal's land.
static func tick(runtime: Object, delta: float) -> void:
	if (runtime.state.accepted as Dictionary).is_empty(): return
	_clock += delta
	if _clock < 1.0: return
	if not _ready_for.has(int(runtime.state.accepted.get("quest_id",0))):
		# The goal's tables are read here, right after entering the game or
		# taking the quest, and not at the first counted kill.
		_ready_for = {int(runtime.state.accepted.get("quest_id",0)):true}
		members(int(goal(runtime).get("class_id",0)))
	# A long stall (a loading screen) is not time spent on the land.
	var seconds: int = mini(floori(_clock),5)
	_clock = fmod(_clock,1.0)
	if runtime.save_blocked or claimed(runtime): return
	var target: Dictionary = goal(runtime)
	if int(target.get("type",0)) != GOAL_STAY or done(runtime): return
	var world: Object = runtime._w()
	if world == null or int(world.hp) <= 0 or land(world) != int(target.class_id): return
	seconds += int(runtime.state.accepted.get("seconds",0))
	runtime.state.accepted["seconds"] = seconds%60
	if seconds >= 60:
		_add(runtime,target)
		world._request_deferred_save()

static func land(world: Object) -> int:
	var map: Variant = world.get("field_map")
	var definition: Variant = map.get("definition") if map is Object else null
	return int(definition.get("source_land_id",0)) if definition is Dictionary else 0

static func _add(runtime: Object, target: Dictionary) -> void:
	# A kill after the weekly change belongs to no quest any more.
	turn_week(runtime)
	if (runtime.state.accepted as Dictionary).is_empty() or progress(runtime) >= int(target.amount): return
	runtime.state.accepted["progress"] = progress(runtime)+1
	var world: Object = runtime._w()
	var ui: Variant = world.hud.get("original_main_ui_controller")
	if is_instance_valid(ui) and ui.has_method("domination_window_is_open") and ui.domination_window_is_open(): ui._domination_window.quest_progressed()
	if not done(runtime): return
	runtime.state.accepted["done"] = 1
	world.hud.show_message("%s 완료 · 지배석 퀘스트에서 보상을 받으세요 (다음 주까지)" % title(runtime))
	world._request_deferred_save()

## The original reward items, granted with the claim in one save: last week's
## first while it waits.
static func claim(runtime: Object) -> Dictionary:
	if runtime.save_blocked: return _fail("지배석 저장을 확인해 주세요")
	var late: Dictionary = carried(runtime)
	var quest: Dictionary = accepted(runtime) if late.is_empty() else late
	if quest.is_empty(): return _fail("이번 주에 수락한 퀘스트가 없습니다")
	if late.is_empty() and claimed(runtime): return _fail("이미 받은 보상입니다")
	if late.is_empty() and not done(runtime): return _fail("퀘스트 목표를 아직 달성하지 않았습니다")
	var world: Object = runtime._w()
	var grants: Array = []
	for reward: Dictionary in quest.get("rewards",[]): grants.append({"item_class_id":int(reward.item_class_id),"amount":int(reward.amount),"bless_raw":1,"enchant":0})
	if grants.is_empty(): return _fail("보상이 없는 퀘스트입니다")
	var issued: Dictionary = SUPPLY.stage(world,grants,{"kind":"domination_stone_quest523","quest_id":int(quest.quest_id)})
	if not issued.get("ok",false): return _fail(str(issued.get("error","보상 지급 준비 실패"))+" · 퀘스트 보상 보존")
	var before: Dictionary = {"accepted":runtime.state.accepted.duplicate(),"carried":runtime.state.carried}
	if late.is_empty(): runtime.state.accepted["claimed"] = 1
	else: runtime.state.carried = {}
	if world._save_game(true,issued.overrides) != OK:
		runtime.state.merge(before,true)
		return _fail("퀘스트 보상 저장 실패 · 보상 보존")
	world.inventory = issued.overrides.inventory
	world.item_instances = issued.overrides.item_instances
	SUPPLY.note_committed_acquisitions(world,issued.acquired_classes)
	world.hud.refresh_inventory(world.inventory)
	world.publish_bag_change_hud("domination_stone_quest.claim")
	return {"ok":true,"title":str(quest.title),"rewards":grants}

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}
