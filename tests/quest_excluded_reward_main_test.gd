extends SceneTree
## A quest whose reward names an item cut from the game (the deleted tutorial
## currency #6171, a declared dummy) grants the rest and notes what was left
## out. The note is written from the original row (its own name), the save asked
## for the marker "[튜토리얼]": the save was refused, so the quest could never be
## taken ("저장 실패 · 보상/완료 미적용"), and 모두 받기 stopped at it (since #590).
## Without the pack: the rule's own notes pass, in the form with the original
## name and in the form with the marker; anything the rule would not write fails.
## With the pack, on actual Main: every quest and class with such a reward is
## counted; each one the class can reach is taken and saved, read back, grants
## nothing of the cut item; 모두 받기 takes it together with others.
const DUMMY = preload("res://scripts/quests/source_dummy523.gd")
const TUTORIAL = preload("res://scripts/content523/tutorial523.gd")
const SERVICE = preload("res://scripts/quests/quest_service.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CURRENCY: int = 6171
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("QUEST_EXCLUDED_REWARD_FAIL ", label)
	return ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	notes()
	if PRESENCE.definitions(): await on_main()
	print("QUEST_EXCLUDED_REWARD_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "quests with a cut reward item on actual Main")))
	quit(0 if failures.is_empty() else 1)

func problem_of(id: int, note: Variant) -> String:
	var state: Dictionary = {"claimed":{"m523:quest:74802":true}, "source_dummy_rewards":{"m523:quest:74802":[{"reward_id":1,"item_class_id":id,"evidence":note}]}}
	# As a restart reads it, and as it is written.
	var read: String = SERVICE.validate_saved_state(JSON.parse_string(JSON.stringify(state)))
	check(read == SERVICE.validate_saved_state(state), "written and read back are judged alike")
	return read

func notes() -> void:
	var original: Dictionary = DUMMY.item_evidence({"ID":CURRENCY,"Name":"[튜토리얼][화폐] 뽑기용 화폐"})
	check(problem_of(CURRENCY, original) == "", "the note with the item's original name is saved: " + problem_of(CURRENCY, original))
	check(problem_of(CURRENCY, DUMMY.item_id_evidence(CURRENCY)) == "", "the note with the marker is saved")
	for id: int in DUMMY.ITEM_DECLARATIONS: check(problem_of(id, DUMMY.item_id_evidence(id)) == "", "a declared dummy's note is saved: %d" % id)
	check(problem_of(999, DUMMY.item_evidence({"ID":999,"Name":"[더미] 상자"})) == "", "an item marked [더미] too")
	check(problem_of(224753, original) != "" and problem_of(26, original) != "", "another item's note is refused")
	check(problem_of(26, DUMMY.item_id_evidence(26)) != "" and problem_of(CURRENCY, null) != "" and problem_of(CURRENCY, {}) != "", "an ordinary item, or no note, is refused")
	for field: String in original:
		var other: Dictionary = original.duplicate(true)
		other[field] = 7 if field == "source_value" else "다른 값"
		check(problem_of(CURRENCY, other) != "", "a changed %s is refused" % field)
		other.erase(field)
		check(problem_of(CURRENCY, other) != "", "a missing %s is refused" % field)

func gate(row: Dictionary) -> String:
	return w.quest_service.source.gate(row, w.quest_auto.context, w.quest_service.claimed, int(Time.get_unix_time_from_system()))

## Marks what the quest asks for before it as done; "" when it opens.
func open_quest(row: Dictionary) -> String:
	for turn: int in 400:
		var reason: String = gate(row)
		if not reason.begins_with("선행 퀘스트 "): return reason
		w.quest_service.claimed["m523:quest:" + reason.get_slice(" ", 2)] = true
	return "선행 퀘스트가 끝나지 않음"

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer = -100000
	if not check(QA.enter_game(w, "암흑기사"), "actual Main"): return
	for frame: int in 30: await process_frame
	var service: Object = w.quest_service
	var auto: Object = w.quest_auto
	auto.auto_claim = false
	auto.scan_ready_enabled = false
	if not check(service.source.quests.size() > 3000, "the original quests are there"): return
	ran = true
	var touched: Array[Dictionary] = []
	var items: Dictionary = {}
	for row: Dictionary in service.source.quests:
		for reward: Dictionary in service.source.full(row).source_rewards:
			if str(reward.type_name) != "Item" or DUMMY.item_evidence(reward.get("source_item", {})).is_empty(): continue
			items[int(reward.RewardClassID)] = str(reward.source_item.get("Name", ""))
			if touched.is_empty() or touched.back() != row: touched.append(row)
	evidence["items"] = items
	evidence["quests"] = touched.size()
	var first: Dictionary = service.export_state().duplicate(true)
	var per_class: Dictionary = {}
	var closed: Dictionary = {}
	var taken: Dictionary = {}
	w.level = 100
	for class_id: int in w.CLASS_CATALOG.JOB_NAMES if w.get("CLASS_CATALOG") != null else preload("res://scripts/characters/class_catalog.gd").JOB_NAMES:
		var job: String = preload("res://scripts/characters/class_catalog.gd").JOB_NAMES[class_id]
		w.job_class = job
		for row: Dictionary in touched:
			service.import_state(first)
			auto.refresh_context(w)
			var id: String = str(row.id)
			var plan: Dictionary = service.source.reward_plan(row, auto.context)
			if not plan.ok or plan.source_dummy_rewards.is_empty(): continue
			per_class[job] = int(per_class.get(job, 0)) + 1
			var reason: String = open_quest(row)
			if not reason.is_empty():
				var kind: String = "%s: %s" % [job, reason]
				closed[kind] = int(closed.get(kind, 0)) + 1
				continue
			auto.retry_at = 0.0
			w._claim_quest(id)
			if not check(service.claimed.has(id) and auto.failures.get(id, "") == "", "%s takes quest %s: %s" % [job, id, auto.failures.get(id, "")]): continue
			if not taken.has(job): taken[job] = []
			taken[job].append(id.get_slice(":", 2).to_int())
			var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
			check(disk.quest_state.claimed.has(id) and disk.quest_state.source_dummy_rewards[id].size() == plan.source_dummy_rewards.size() and SERVICE.validate_saved_state(disk.quest_state) == "", "%s %s: saved with what was left out" % [job, id])
			check(not w.inventory.keys().any(func(name: String) -> bool: return name.contains("뽑기용 화폐")), "%s %s: the cut item is not given" % [job, id])
	evidence["with a cut reward"] = per_class
	evidence["not open here"] = closed
	evidence["taken"] = taken
	for pair: Array in [["암흑기사",74802],["총사",71144],["기사",60012]]:
		check(pair[1] in taken.get(pair[0], []), "%s takes the reported quest %d" % pair)
	all_at_once(first, touched)
	w._load_game(true)
	check(not service.save_blocked, "the save opens again")
	w.queue_free()
	await process_frame

## 모두 받기 with one of them among ordinary quests.
func all_at_once(first: Dictionary, touched: Array[Dictionary]) -> void:
	var service: Object = w.quest_service
	var auto: Object = w.quest_auto
	service.import_state(first)
	w.job_class = "암흑기사"
	auto.refresh_context(w)
	auto.retry_at = 0.0
	auto.ready.clear()
	var special: String = ""
	for row: Dictionary in touched:
		if int(row.source_id) == 74802 and open_quest(row).is_empty(): special = str(row.id)
	var others: Array[String] = []
	for row: Dictionary in service.source.quests:
		if others.size() == 40: break
		if str(row.id) == special or service.claimed.has(str(row.id)) or not gate(row).is_empty(): continue
		var plan: Dictionary = service.source.reward_plan(row, auto.context)
		if plan.ok and plan.items.is_empty() and plan.source_dummy_rewards.is_empty() and int(plan.get("blessing", 0)) == 0: others.append(str(row.id))
	for id: String in others + [special]: auto.ready[id] = true
	var result: Dictionary = w.claim_all_quests()
	evidence["all at once"] = result
	check(not special.is_empty() and others.size() > 5, "one such quest among %d others" % others.size())
	check(result.claimed == others.size() + 1 and result.failed == 0 and service.claimed.has(special), "모두 받기 takes all of them: %s" % str(result))
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	check(others.all(func(id: String) -> bool: return disk.quest_state.claimed.has(id)) and disk.quest_state.claimed.has(special), "and all are saved")
