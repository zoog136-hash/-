extends SceneTree
## Local Trial Tower ItemCollect objective drop (scripts/dungeons/local_tower_host.gd).
## release_screens_developer_text_main_test showed "TWILIGHT 도전 목표물" 16
## times in the bag on the original pack. The drop now carries the goal item's
## original name (Goal.GoalClassID 135434, read from the original tables by the
## native record's own rule) and nothing when that row is not installed.
## Synthetic fixtures only: the name map below stands in for the original
## tables, it is not original data and proves no original name.
const LOCAL_TOWER = preload("res://scripts/dungeons/local_tower_host.gd")
const DUNGEON_RUNS = preload("res://scripts/dungeons/dungeon_run_service.gd")
const GOAL_ITEM := 135434
const FIXTURE_NAME := "fixture goal item"

var failures: int = 0

class FakeDungeons extends RefCounted:
	var data: Dictionary = {}
	func stage(kind: String, identifier: int) -> Dictionary:
		for row: Dictionary in data.get(kind, []):
			if int(row.stage.ID) == identifier: return row.duplicate(true)
		return {}

class FakeRuns extends RefCounted:
	var state: Dictionary = {}

class FakeLoot extends RefCounted:
	var spawned: Array = []
	func spawn(name: String, position: Vector2, amount: int, _bless: String, extra: Dictionary) -> void:
		spawned.append({"name":name,"position":position,"amount":amount,"extra":extra})

class FakeWorld extends Node:
	const DUNGEON_RUNS = preload("res://scripts/dungeons/dungeon_run_service.gd")
	var item_db: Array = []
	var source_dungeons := FakeDungeons.new()
	var source_dungeon_runs := FakeRuns.new()
	var ground_loot := FakeLoot.new()
	var field_map: Node
	var player: Node2D
	var local_dungeon_failure_pending := false
	var local_dungeon_session_id := "session"
	var active_map_id := "local-map"
	var events: Array = []
	func _find_catalog_item_record(item_name: String, _source_id: String = "") -> Dictionary:
		for item: Dictionary in item_db:
			if item.get("name","") == item_name: return item
		return {}
	func _queue_dungeon_event(kind: String, token: String, item_id: int) -> void:
		events.append([kind, token, item_id])

class FakeMonster extends Node2D:
	var is_boss := false
	var life_id := 1

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("LOCAL_TOWER_OBJECTIVE_FAIL: ", label)

func _initialize() -> void:
	var world := _world()
	_no_original_row(world)
	_original_name(world)
	LOCAL_TOWER.test_names = null
	world.free()
	print("LOCAL_TOWER_OBJECTIVE_TEST failures=%d" % failures)
	if failures == 0: print("LOCAL_TOWER_OBJECTIVE_OK")
	quit(0 if failures == 0 else 1)

func _world() -> FakeWorld:
	var world := FakeWorld.new()
	world.field_map = Node.new()
	world.player = Node2D.new()
	world.add_child(world.field_map)
	world.add_child(world.player)
	var item_goal := {"type":"ItemCollect","row":{"ID":42,"GoalClassID":float(GOAL_ITEM),"Amount":3},"item":{}}
	var kill_goal := {"type":"AnyNpcKill","row":{"ID":41,"GoalClassID":0,"Amount":42},"item":null}
	var stage := {"stage":{"ID":7,"IsHard":false,"TimeLimit":600},"type":"Normal","place":{"land":{"ID":9}},"goals":[item_goal],"normal_rewards":[],"immediate_rewards":[]}
	var second := {"stage":{"ID":8,"IsHard":true,"TimeLimit":600},"type":"Normal","place":{"land":{"ID":9}},"goals":[item_goal.duplicate(true)],"normal_rewards":[],"immediate_rewards":[]}
	var kills := {"stage":{"ID":4,"IsHard":false,"TimeLimit":600},"type":"Normal","place":{"land":{"ID":9}},"goals":[kill_goal],"normal_rewards":[],"immediate_rewards":[]}
	world.source_dungeons.data = {"tower":[kills, stage, second]}
	var now := int(Time.get_unix_time_from_system())
	world.source_dungeon_runs.state = {"active":{"id":"run-7","host_kind":"twilight_local","status":"active","stage_id":7,"map_id":"local-map","cycle":1,"local_deadline":now + 600},"local_settings":{"enabled":true,"time_scale":1}}
	return world

func _kill(world: FakeWorld) -> void:
	var monster := FakeMonster.new()
	world.add_child(monster)
	monster.global_position = Vector2(12, 34)
	LOCAL_TOWER.kill(world, monster, world.source_dungeon_runs.state.active)
	monster.free()

func _no_original_row(world: FakeWorld) -> void:
	# Core gate: no original definitions are installed.
	LOCAL_TOWER.test_names = null
	check(LOCAL_TOWER.goal_item_name(GOAL_ITEM).is_empty(), "without the original tables the goal item has no name")
	LOCAL_TOWER.test_names = {}
	LOCAL_TOWER.install_definition(world)
	check(world.item_db.is_empty(), "no stand-in definition is installed without the original name")
	_kill(world)
	check(world.ground_loot.spawned.is_empty() and world.events.is_empty(), "no stand-in objective drop without the original name")

func _original_name(world: FakeWorld) -> void:
	LOCAL_TOWER.test_names = {GOAL_ITEM: FIXTURE_NAME}
	LOCAL_TOWER.install_definition(world)
	LOCAL_TOWER.install_definition(world)
	check(world.item_db.size() == 1, "one definition per distinct goal item, installed once: " + str(world.item_db))
	var definition: Dictionary = world.item_db[0] if not world.item_db.is_empty() else {}
	check(definition.get("name") == FIXTURE_NAME and definition.get("source") == LOCAL_TOWER.SOURCE_TAG and definition.get("source") == "twilight_local_dungeon", "definition uses the original goal item name and the local source tag")
	check(not definition.has("source_item_class_id") and not definition.has("sourceId") and not definition.get("source_m_native_item", false), "the local stack claims no native ItemClass identity")
	check(not str(definition.get("name","")).contains(" · 원본#"), "the plain name is not the native record's \"<name> · 원본#<ID>\" key, so the stacks never merge")
	_kill(world)
	check(world.ground_loot.spawned.size() == 1, "one objective drop per ordinary monster life")
	var drop: Dictionary = world.ground_loot.spawned[0] if not world.ground_loot.spawned.is_empty() else {}
	var record: Dictionary = drop.get("extra", {}).get("item_record", {})
	check(drop.get("name") == FIXTURE_NAME and record.get("name") == FIXTURE_NAME and drop.get("amount") == 1 and drop.get("position") == Vector2(12, 34), "the floor drop carries the original name: " + str(drop))
	# world._source_dungeon_pickup counts exactly these fields.
	check(record.get("source") == "twilight_local_dungeon" and record.get("dungeon_run_id") == "run-7" and record.get("declared_goal_id") == GOAL_ITEM and typeof(record.get("declared_goal_id")) == TYPE_INT, "pickup counting keys (source tag, run id, goal item id) are kept: " + str(record))
	check(world.events.is_empty(), "an ItemCollect kill is not counted as a kill event")
	for item: Dictionary in world.item_db + [record]:
		check(not str(item.get("name","")).contains("TWILIGHT") and not str(item.get("name","")).contains("도전 목표물"), "no developer wording in a player-visible name")
	# A kill-goal floor stays a kill event and drops nothing.
	world.source_dungeon_runs.state.active.stage_id = 4
	_kill(world)
	check(world.ground_loot.spawned.size() == 1 and world.events.size() == 1 and world.events[0][0] == "kill", "AnyNpcKill floors still record kills")
