extends SceneTree
## Kill/pickup bookkeeping without per-event full scans, same results
## (2026-12-07 "최적화쪽도 개선해"):
## - quest_service.record_kill/record_pickup walk only the quests whose
##   objective can match (kind/target index), in the original list order, and
##   see quests appended later;
## - events_domain.event (season pass quests) scans indexed candidates: every
##   result equals the full scan (goal_kind_filter = false) over a fixture with
##   several passes, daily/season lists, server limits, time windows, class
##   goals, NPC groups, prerequisites and claimed tokens; a state edited after
##   the previous event is still validated (the hash memo never skips a check
##   for changed content).
##   godot --headless --path <repo> --script res://tests/hunt_event_index_test.gd
const QUESTS = preload("res://scripts/quests/quest_service.gd")
const EVENTS = preload("res://scripts/unconfirmed523/events_domain.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("HUNT_EVENT_INDEX_FAIL: " + label)

class FixtureSource extends RefCounted:
	var tables: Dictionary = {}
	func rows(table: String) -> Array:
		return tables.get(table, [])
	func row(table: String, id: int) -> Dictionary:
		for entry in rows(table):
			if int(entry.get("ID", 0)) == id:
				return entry
		return {}

## The quest loops as they were (every quest per event).
func _reference_kill(service: Object, progress: Dictionary, monster_name: String, is_boss: bool) -> void:
	for quest: Dictionary in service.quests:
		var id: String = str(quest["id"])
		if service.claimed.has(id): continue
		var objective: Dictionary = quest["objective"]
		if str(objective.get("kind", "")) != "kill": continue
		var target: String = str(objective.get("target", ""))
		if target != "*" and target != monster_name and not (target == "@boss" and is_boss): continue
		progress[id] = mini(int(objective.get("count", 1)), int(progress.get(id, 0)) + 1)

func _reference_pickup(service: Object, progress: Dictionary, item_name: String, quantity: int) -> void:
	if quantity <= 0: return
	for quest: Dictionary in service.quests:
		var id: String = str(quest["id"])
		if service.claimed.has(id): continue
		var objective: Dictionary = quest["objective"]
		if str(objective.get("kind", "")) == "collect" and str(objective.get("target", "")) == item_name:
			progress[id] = mini(int(objective.get("count", 1)), int(progress.get(id, 0)) + quantity)

func _quest_service() -> void:
	var service = QUESTS.new()
	var monsters: Array[String] = ["오크", "늑대", "@boss", "*", "해골"]
	var items: Array[String] = ["뼈", "가죽", "아데나"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var rows: Array[Dictionary] = []
	for index: int in 400:
		var roll: int = index % 7
		var objective: Dictionary
		if roll == 0: objective = {"kind":"kill", "target":monsters[rng.randi_range(0, monsters.size() - 1)], "count":rng.randi_range(1, 30)}
		elif roll == 1: objective = {"kind":"collect", "target":items[rng.randi_range(0, items.size() - 1)], "count":rng.randi_range(1, 30)}
		elif roll == 2: objective = {"kind":"level", "target":"", "count":10}
		else: objective = {"kind":"source", "target":"", "count":1}
		rows.append({"id":"q%d" % index, "objective":objective})
	service.quests.assign(rows)
	service.claimed = {"q0": true, "q7": true}
	var expected: Dictionary = {}
	for step: int in 600:
		if step == 300:
			# Rows appended after the index was built are seen by the next event.
			service.quests.append({"id":"late_kill", "objective":{"kind":"kill", "target":"오크", "count":5}})
			service.quests.append({"id":"late_collect", "objective":{"kind":"collect", "target":"뼈", "count":5}})
		if rng.randi_range(0, 1) == 0:
			var name: String = ["오크", "늑대", "해골", "드레이크"][rng.randi_range(0, 3)]
			var boss: bool = rng.randi_range(0, 4) == 0
			service.record_kill(name, boss)
			_reference_kill(service, expected, name, boss)
		else:
			var item: String = items[rng.randi_range(0, items.size() - 1)]
			var amount: int = rng.randi_range(0, 3)
			service.record_pickup(item, amount)
			_reference_pickup(service, expected, item, amount)
	check(JSON.stringify(service.progress) == JSON.stringify(expected), "indexed quest progress equals the full walk, same key order")
	check(service.progress.has("late_kill") and service.progress.has("late_collect"), "quests appended later receive progress")
	check(not service.progress.has("q0") and not service.progress.has("q7"), "claimed quests are not advanced")

func _fixture() -> FixtureSource:
	var source := FixtureSource.new()
	var quests: Array = []
	var goals: Array = []
	var links: Array = []
	var pass_quests: Array = []
	var prerequisites: Array = []
	var goal_types: Array = [62, 72, 10, 17, 62, 72, 999]
	for index: int in 60:
		var quest_id: int = 1000 + index
		var reset: int = [0, 11, 11, 0, 7][index % 5]
		var start_id: int = [0, 1, 2, 0, 3][index % 5]
		var end_id: int = [0, 4, 0, 5, 0][index % 5]
		quests.append({"ID":quest_id, "TypeID":102 if index % 9 != 0 else 5, "QuestResetType":reset, "StartTime":start_id, "EndTime":end_id, "ServerLimitSetID":[0, 1, 2][index % 3]})
		for goal_index: int in 1 + index % 2:
			var goal_id: int = quest_id * 10 + goal_index
			var type_id: int = goal_types[(index + goal_index) % goal_types.size()]
			goals.append({"ID":goal_id, "GoalTypeID":type_id, "Amount":1 + (index % 4) * 3, "GoalClassID":[7, 8][index % 2], "CharacterClassID":[0, 0, 1, 2][index % 4]})
			links.append({"QuestID":quest_id, "GoalID":goal_id, "GoalPredicateTypeID":1 if index % 11 != 0 else 2})
		pass_quests.append({"ID":5000 + index, "PassSystemQuestListID":[60, 61, 62][index % 3], "QuestID":quest_id})
		if index % 13 == 0: prerequisites.append({"QuestID":quest_id, "PrerequisiteQuestID":1})
	# A quest listed by two passes and twice in one list (first list wins).
	pass_quests.append({"ID":6000, "PassSystemQuestListID":61, "QuestID":1003})
	pass_quests.append({"ID":6001, "PassSystemQuestListID":60, "QuestID":1003})
	source.tables = {
		"PassSystem": [
			{"ID":50, "PassSystemTypeID":12, "IsActive":true, "PassSystemQuestListID":60, "PassSystemDailyQuestListID":61, "ServerLimitSetID":0},
			{"ID":51, "PassSystemTypeID":12, "IsActive":true, "PassSystemQuestListID":62, "PassSystemDailyQuestListID":0, "ServerLimitSetID":0, "SeasonStartDateTimeID":1, "SeasonEndDateTimeID":4},
			{"ID":52, "PassSystemTypeID":12, "IsActive":false, "PassSystemQuestListID":61, "PassSystemDailyQuestListID":0},
			{"ID":53, "PassSystemTypeID":3, "IsActive":true, "PassSystemQuestListID":60, "PassSystemDailyQuestListID":0},
			{"ID":54, "PassSystemTypeID":12, "IsActive":true, "PassSystemQuestListID":61, "PassSystemDailyQuestListID":60, "ServerLimitSetID":2}],
		"PassSystemQuest": pass_quests,
		"QuestView": quests,
		"QuestGoal": links,
		"Goal": goals,
		"QuestPrerequisite": prerequisites,
		"ServerLimit": [{"ID":1, "ServerLimitSetID":1, "ServiceRegionCode":"KR", "WorldNo":1}, {"ID":2, "ServerLimitSetID":2, "ServiceRegionCode":"KR", "WorldNo":9}],
		"NpcClassForNpcGroup": [{"ID":1, "NpcClassID":45, "NpcGroupID":7, "ServerLimitSetID":0}, {"ID":2, "NpcClassID":46, "NpcGroupID":8, "ServerLimitSetID":1}, {"ID":3, "NpcClassID":47, "NpcGroupID":8, "ServerLimitSetID":2}],
		"DateTimes_Korean": [
			{"ID":1, "Year":2026, "Month":11, "Day":1, "Hour":5, "Minute":0, "Second":0},
			{"ID":2, "Year":2026, "Month":12, "Day":20, "Hour":5, "Minute":0, "Second":0},
			{"ID":3, "Year":2026, "Month":10, "Day":1, "Hour":0, "Minute":0, "Second":0},
			{"ID":4, "Year":2026, "Month":12, "Day":31, "Hour":5, "Minute":0, "Second":0},
			{"ID":5, "Year":2026, "Month":11, "Day":15, "Hour":0, "Minute":0, "Second":0}],
	}
	return source

func _events() -> void:
	var source := _fixture()
	var indexed = EVENTS.new()
	indexed.setup(source)
	var full = EVENTS.new()
	full.setup(source)
	full.goal_kind_filter = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 724
	var base_now: int = Time.get_unix_time_from_datetime_string("2026-11-10T12:00:00")
	var state_a: Dictionary = indexed.initial_state()
	var state_b: Dictionary = full.initial_state()
	var compared: int = 0
	var progressed: int = 0
	var now: int = base_now
	for step: int in 400:
		now += rng.randi_range(0, 4) * 3600 * 6
		var context: Dictionary = {"now":now, "nowUnix":now, "level":60, "class_id":[1, 2, 3][rng.randi_range(0, 2)], "region":"KR", "service_region":"KR",
			"world_no":[1, 9][rng.randi_range(0, 1)], "event_counters":{}, "time_policy":{"utc_offset_minutes":[540, 0][step % 2]}, "twilight_policy":{}}
		var kind: String = ["kill", "kill", "kill", "blessing_use", "enchant_success", "pickup"][rng.randi_range(0, 5)]
		var event: Dictionary = {"kind":kind, "source_id":[0, 45, 46, 47][rng.randi_range(0, 3)], "amount":rng.randi_range(1, 3), "event_id":"e%d" % step}
		var a: Dictionary = indexed.event(event, context, state_a)
		var b: Dictionary = full.event(event, context, state_b)
		compared += 1
		if a.get("ok", false) != b.get("ok", false) or JSON.stringify(a.get("state", {})) != JSON.stringify(b.get("state", {})):
			check(false, "event %d (%s) indexed == full scan" % [step, kind])
			break
		if a.get("ok", false):
			if a.state.quest_progress.size() > state_a.quest_progress.size(): progressed += 1
			state_a = a.state
			state_b = b.state
	check(compared == 400 and progressed > 5, "400 mixed events compared, %d advanced pass quests" % progressed)
	# A returned state edited afterwards is validated again (no skipped check).
	var context: Dictionary = {"now":now, "nowUnix":now, "level":60, "class_id":1, "region":"KR", "service_region":"KR", "world_no":1, "event_counters":{}, "time_policy":{"utc_offset_minutes":540}, "twilight_policy":{}}
	var fresh: Dictionary = indexed.event({"kind":"kill", "source_id":45, "amount":1, "event_id":"last"}, context, state_a)
	check(fresh.get("ok", false), "the next event on the returned state succeeds")
	if fresh.get("ok", false) and not fresh.state.quest_progress.is_empty():
		var damaged: Dictionary = fresh.state.duplicate(true)
		var token: String = damaged.quest_progress.keys()[0]
		var goal_key: String = damaged.quest_progress[token].keys()[0]
		damaged.quest_progress[token][goal_key] = 100000
		check(not indexed.event({"kind":"kill", "source_id":45, "amount":1, "event_id":"damaged"}, context, damaged).get("ok", true), "a damaged copy of the returned state is still rejected")
		var corrupt: Dictionary = fresh.state.duplicate(true)
		corrupt.rng_state = "x"
		check(not indexed.event({"kind":"pickup", "source_id":1, "amount":1, "event_id":"corrupt"}, context, corrupt).get("ok", true), "a corrupted state is rejected for any event kind")
	indexed.setup(source)
	check(indexed.event({"kind":"kill", "source_id":45, "amount":1, "event_id":"after_setup"}, context, state_a).get("ok", false), "setup() rebuilds the index and memo")

func _initialize() -> void:
	_quest_service()
	_events()
	print("HUNT_EVENT_INDEX_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
