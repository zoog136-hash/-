extends SceneTree
## Attempt histories that only grew and blocked play at 10000 rows (사용자 결정
## 2026-12-08 "기록 다 삭제"):
## - weapon mastery: only point purchases, confirmed point credits and server
##   transfers keep a receipt; other attempts write none and old ones are
##   dropped (mastery523.compact_receipts);
## - Tower of Trials: finished runs and older cycles are dropped, the active run,
##   the newest cycle per mode/clock and one holy experience-award receipt stay
##   (dungeon_run_service.compact_history).
## A second compaction drops nothing (one-time on an existing save).
const MASTERY = preload("res://scripts/mastery/mastery523.gd")
const RUNS = preload("res://scripts/dungeons/dungeon_run_service.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var mastery: Dictionary = {"version":1,"weapons":{},"purchase_count":1,"receipts":{
		"purchase:1":{"kind":"point_purchase","payment_id":1,"period":3},
		"credit:1":{"kind":"confirmed_point_credit"},
		"lock:1":{"kind":"color_lock"},"acquire:1":{"kind":"level_option_acquire","charge":{}},
		"reset:1":{"kind":"option_field_reset"},"repair:1":{"kind":"partial_option_repair"}}}
	check(MASTERY.compact_receipts(mastery) == 4, "four attempt receipts dropped")
	check(mastery.receipts.keys() == ["purchase:1","credit:1"], "purchase and confirmed credit receipts kept")
	check(MASTERY.compact_receipts(mastery) == 0, "a second compaction drops nothing")
	var runs: Dictionary = {"active":{"id":"tower:3:9"},"cycles":{
		"normal:kst:4":{"tries":1,"purchases":0},"normal:kst:5":{"tries":1,"purchases":0},"hard:kst:2":{"tries":1,"purchases":0}},
		"settled":{
		"tower:1:2":{"stage_id":1,"immediate":false,"reward_rows":[{"RewardTypeID":1,"RewardClassID":281}]},
		"tower:1:3":{"stage_id":1,"immediate":false,"reward_rows":[{"RewardTypeID":1,"RewardClassID":281}]},
		"tower:2:4":{"stage_id":2,"immediate":false,"reward_rows":[{"RewardTypeID":2,"RewardClassID":7}]},
		"tower:3:9":{"stage_id":3,"immediate":false,"reward_rows":[]},
		"immediate:2:kst:4":{"stage_id":2,"immediate":true,"reward_rows":[]},
		"immediate:2:kst:5":{"stage_id":2,"immediate":true,"reward_rows":[]}}}
	check(RUNS.compact_history(runs) == 4, "older cycle, two finished runs and the old instant clear dropped: %s" % str(runs.settled.keys()))
	check(runs.cycles.keys() == ["normal:kst:5","hard:kst:2"], "newest cycle per mode and clock kept")
	check(runs.settled.has("tower:3:9") and runs.settled.has("immediate:2:kst:5"), "active run and newest instant clear kept")
	var awards: int = 0
	for receipt: Dictionary in runs.settled.values():
		for row: Dictionary in receipt.reward_rows: if int(row.RewardClassID) == 281: awards += 1
	check(awards == 1, "exactly one holy experience-award receipt kept")
	check(RUNS.compact_history(runs) == 0, "a second compaction drops nothing")
	check(RUNS.compact_history({"cycles":"bad","settled":{}}) == 0 and RUNS.compact_history({"cycles":{1:2},"settled":{"x":3}}) == 0, "malformed input is left to validation")
	print("CAPPED_HISTORY_COMPACTION_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
