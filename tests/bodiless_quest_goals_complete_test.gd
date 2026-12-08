extends SceneTree
## 사용자 결정 2026-12-08: "퀘스트는 얻자마자 완료 조건이야, 이건 건드리지 마".
## The goal NPCs of three main quests - 208 (오림), 400 (눈사람) and 28731
## (잔혹한 아시타지오) - have no original body and are no longer spawned
## (bodiless_npc_spawn_test). Their quests still complete the moment they are
## acquired: the gate never reads an NpcTalk/NpcKill goal, and each one
## unlocks its next main quest. Quest data and logic are not changed.
## Standalone (CI): gate() on rows of the same shape. With the original
## installed (TWILIGHT_PATCH523_CONTENT): the real rows in actual Main.
const SOURCE = preload("res://scripts/quests/source_quest523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CHAINS: Array[Dictionary] = [
	{"quest": 286, "npc": 208, "goal": "NpcTalk", "after": 561, "next": 287},
	{"quest": 44921, "npc": 400, "goal": "NpcKill", "after": 44911, "next": 44931},
	{"quest": 73084, "npc": 28731, "goal": "NpcKill", "after": 73074, "next": 73094},
]
var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("BODILESS_QUEST_GOALS_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func _row(chain: Dictionary) -> Dictionary:
	return {"id": "m523:quest:%d" % chain.quest, "excluded_reasons": [], "blockers": [], "starts_at": 0, "ends_at": 0,
		"definition": {"ID": chain.quest, "TypeID": 1}, "prerequisites": [{"type_name": "Quest", "Value": chain.after}],
		"goals": [{"type_name": chain.goal, "GoalClassID": chain.npc, "Amount": 1, "CharacterClassID": 0, "relation": {"GoalPredicateTypeID": 1}}]}

func run() -> void:
	var source := SOURCE.new()
	for chain: Dictionary in CHAINS:
		var row: Dictionary = _row(chain)
		check(source.gate(row, {"level": 1}, {}, 0) == "선행 퀘스트 %d 필요" % chain.after, "%d waits only for its prerequisite" % chain.quest)
		check(source.gate(row, {"level": 1}, {"m523:quest:%d" % chain.after: true}, 0).is_empty(), "%d opens with no %s progress on NPC %d" % [chain.quest, chain.goal, chain.npc])
	var real: bool = source.load_pack() and source.quests.size() == 3621
	if real: _real()
	print("BODILESS_QUEST_GOALS_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "real_input_checked": real}))
	quit(0 if failures.is_empty() else 1)

func _real() -> void:
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	world.set_process(false)
	world.player.set_physics_process(false)
	check(QA.enter_game(world), "real class creation")
	world.field_population.set_process(false)
	world.player.auto_enabled = false
	var service: Variant = world.quest_service
	world.level = 99
	for chain: Dictionary in CHAINS:
		var id: String = "m523:quest:%d" % chain.quest
		var next: String = "m523:quest:%d" % chain.next
		var row: Dictionary = service.source.full(service.index.get(id, {}))
		var goal_npcs: Array = []
		for goal: Dictionary in row.get("goals", []): goal_npcs.append(int(goal.GoalClassID))
		check(goal_npcs.has(chain.npc), "%s names NPC %d as its goal" % [id, chain.npc])
		service.claimed["m523:quest:%d" % chain.after] = true
		world.quest_auto.refresh_context(world)
		check(service.source.gate(service.index.get(next, {}), world.quest_auto.context, service.claimed, 0) == "선행 퀘스트 %d 필요" % chain.quest, "%s waits for %s" % [next, id])
		world.quest_auto.retry_at = 0.0
		var ids: Array[String] = [id]
		check(world.quest_auto.complete(world, ids), "%s completes on acquisition (%s)" % [id, str(world.quest_auto.failures.get(id, ""))])
		check(service.claimed.has(id) and int(service.progress.get(id, 0)) == 0, "%s is claimed with zero goal progress" % id)
		var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		check(disk is Dictionary and disk.quest_state.claimed.has(id), "%s is saved as completed" % id)
		world.quest_auto.refresh_context(world)
		check(service.source.gate(service.index.get(next, {}), world.quest_auto.context, service.claimed, 0) != "선행 퀘스트 %d 필요" % chain.quest, "%s advances to the next main quest %s" % [id, next])
	world.queue_free()
