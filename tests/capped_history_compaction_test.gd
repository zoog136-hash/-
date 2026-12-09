extends SceneTree
## Attempt histories that only grew and blocked play at 10000 rows (사용자 결정
## 2026-12-08 "기록 다 삭제"):
## - weapon mastery: only point purchases, confirmed point credits and server
##   transfers keep a receipt; other attempts write none and old ones are
##   dropped (mastery523.compact_receipts);
## - Tower of Trials and dungeon play ("던전 기록도 필요 없으면 전부 삭제해"):
##   every receipt is dropped after the single values a later action reads are
##   derived from it (instant clear "<clock>:<cycle>" per stage, holy experience
##   award, Orim synergy grants), and only the newest cycle / day of tries per
##   mode stays (dungeon_run_service / dungeon_play_service.compact_history).
## - card receipts: only quest-issued rows (quest_reserved_spare) are kept
##   (card_draw_fusion.dropped_receipts tells world to back the save up first).
## A second compaction drops nothing (one-time on an existing save).
const MASTERY = preload("res://scripts/mastery/mastery523.gd")
const RUNS = preload("res://scripts/dungeons/dungeon_run_service.gd")
const SHOP = preload("res://scripts/shop/source523_shop_runtime.gd")
const PLAY = preload("res://scripts/dungeons/dungeon_play_service.gd")
const DEATH = preload("res://scripts/death/runtime.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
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
		"normal:kst:4":{"tries":1,"purchases":0},"normal:kst:5":{"tries":1,"purchases":0},"hard:kst:2":{"tries":1,"purchases":0},"hard:kst:1":{"tries":2,"purchases":1}},
		"immediate_claims":{"7":"kst:9"},
		"settled":{
		"tower:1:2":{"stage_id":1,"immediate":false,"reward_rows":[{"RewardTypeID":1,"RewardClassID":281}]},
		"tower:1:3":{"stage_id":1,"immediate":false,"reward_rows":[{"RewardTypeID":1,"RewardClassID":281}]},
		"tower:2:4":{"stage_id":2,"immediate":false,"reward_rows":[{"RewardTypeID":2,"RewardClassID":7}]},
		"tower:3:9":{"stage_id":3,"immediate":false,"reward_rows":[]},
		"immediate:2:kst:5":{"stage_id":2,"immediate":true,"reward_rows":[]},
		"immediate:2:kst:4":{"stage_id":2,"immediate":true,"reward_rows":[]},
		"immediate:6:kst:3":{"stage_id":6,"immediate":true,"reward_rows":[]},
		"immediate:7:kst:8":{"stage_id":7,"immediate":true,"reward_rows":[]}}}
	check(RUNS.compact_history(runs) == 10, "eight receipts and two older cycles dropped: %s" % str(runs.settled.keys()))
	check(runs.settled.is_empty(), "no Tower of Trials receipt is kept")
	check(runs.cycles.keys() == ["normal:kst:5","hard:kst:2"], "newest cycle per mode and clock kept")
	check(runs.get("immediate_claims") == {"2":"kst:5","6":"kst:3","7":"kst:9"}, "newest instant clear per stage kept as one clock:cycle value: %s" % str(runs.get("immediate_claims")))
	check(runs.get("experience_awarded") == true, "holy experience award derived from a legacy receipt")
	check(RUNS.compact_history(runs) == 0, "a second compaction drops nothing")
	var no_award: Dictionary = {"cycles":{},"settled":{"tower:2:4":{"stage_id":2,"immediate":false,"reward_rows":[{"RewardTypeID":2,"RewardClassID":281}]}}}
	check(RUNS.compact_history(no_award) == 1 and not no_award.has("experience_awarded") and not no_award.has("immediate_claims"), "no award flag or instant-clear value invented")
	var cycles: Dictionary = {"normal:kst:4":{"tries":1},"normal:kst:5":{"tries":0},"normal:other:1":{"tries":1}}
	RUNS._set_cycle(cycles,"normal:kst:5",{"tries":1,"purchases":0})
	check(cycles.keys() == ["normal:kst:5","normal:other:1"] and int(cycles["normal:kst:5"].tries) == 1, "writing a cycle drops the older one of the same mode and clock")
	check(RUNS.compact_history({"cycles":"bad","settled":{}}) == 0 and RUNS.compact_history({"settled":"bad","cycles":[]}) == 0, "malformed containers are left to validation")
	var odd: Dictionary = {"cycles":{1:2,"x":3,"normal:kst:z":{}},"settled":{"x":3,5:{},"immediate:a:b:c":{"reward_rows":"no"},"immediate:4:kst:2":[]},"immediate_claims":{"4":5}}
	RUNS.compact_history(odd)
	check(odd.cycles.size() == 3 and odd.settled.is_empty() and odd.immediate_claims == {"4":"kst:2"}, "malformed rows do not stop the migration: %s" % str(odd))
	# Unbounded histories: shop, dungeon play, death recovery.
	var now: int = 1800000000
	var day: int = 86400
	var shop: Dictionary = {"next_order":9,"clock_highwater":now,"orders":{"3":{"status":"claimed"},"7":{"status":"pending"}},"purchases":{
		"101":[{"at":now-90*day,"quantity":2},{"at":now-50*day,"quantity":3},{"at":now-2*day,"quantity":1}],"202":[{"at":now-60*day,"quantity":1}]}}
	check(SHOP.compact_history(shop, now) == 2, "one claimed order and one folded purchase row removed")
	check(shop.orders.keys() == ["7"] and int(shop.next_order) == 9, "pending order kept, next order id unchanged")
	check(shop.purchases["101"] == [{"at":now-50*day,"quantity":5},{"at":now-2*day,"quantity":1}], "old rows folded into one with the summed quantity; recent rows kept")
	check(shop.purchases["202"].size() == 1, "a single old row stays as it is")
	check(SHOP.compact_history(shop, now) == 0, "a second shop compaction drops nothing")
	var play: Dictionary = {"active":{"id":"orim:5"},"attempts":{"normal:20":1,"normal:21":1,"hard:19":1,"hard:21":1,"normal:x":1},"receipts":{"orim:4":{"rows":[]},"orim:5":{"rows":[]},"own_charger:2":{"rows":[],"kind":"own_recharger_purchase"},
		"enchant:3":{"rows":[],"kind":"own_orim_scroll"},"holy:6":{"rows":[],"kind":"holy"},"holy:8":{"rows":[],"kind":"holy"},
		"orim_synergy:11":{"rows":[],"kind":"orim_synergy","combination_id":11.0},"orim_synergy:12":{"rows":[],"kind":"orim_synergy"}},"synergy_granted":{"3":true}}
	check(PLAY.compact_history(play) == 10, "all eight receipts and two older days dropped: %s" % str(play.receipts.keys()))
	check(play.receipts.is_empty(), "no dungeon-play receipt is kept")
	check(play.get("holy_awarded") == true, "holy water award derived from a legacy receipt")
	check(play.get("synergy_granted") == {"3":true,"11":true,"12":true}, "each synergy grant kept once by combination id: %s" % str(play.get("synergy_granted")))
	check(play.attempts == {"normal:21":1,"hard:21":1,"normal:x":1}, "only the newest day of tries per mode kept: %s" % str(play.attempts))
	check(PLAY.compact_history(play) == 0, "a second dungeon-play compaction drops nothing")
	var plain: Dictionary = {"receipts":{"orim:4":{"rows":[]}},"attempts":{}}
	check(PLAY.compact_history(plain) == 1 and not plain.has("holy_awarded") and not plain.has("synergy_granted"), "no holy or synergy grant invented")
	var tries: Dictionary = {"normal:20":1,"normal:21":0,"hard:20":1}
	PLAY._drop_other_days(tries,"normal:21")
	check(tries.keys() == ["normal:21","hard:20"], "writing today's tries drops the mode's older days")
	check(PLAY.compact_history({"receipts":"bad","attempts":3}) == 0 and PLAY.compact_history({"receipts":{1:2,"orim_synergy:q":{"kind":"orim_synergy"},"h":{"kind":"holy"}},"attempts":{1:2}}) == 3, "malformed rows do not stop the migration")
	var death: Dictionary = {"dead_id":"1","records":[{"id":"1","at":now-30*day},{"id":"2","at":now-20*day},{"id":"3","at":now-2*day}]}
	check(DEATH.compact_history(death, now) == 1 and death.records.size() == 2 and str(death.records[0].id) == "1" and str(death.records[1].id) == "3", "the current death and records still in recovery are kept, an old one dropped")
	check(DEATH.compact_history(death, now) == 0, "a second death compaction drops nothing")
	var card_state: Dictionary = {"source_card_receipts":[{"origin":"quest_current523","card_id":1},{"kind":"source523_fusion_point_reward"},{"origin":"quest_current523_immediate"}]}
	check(CARDS.dropped_receipts(card_state) == 2, "fusion-point and immediate quest card rows are dropped, the quest hold row kept")
	var cards = CARDS.new()
	cards.configure({})
	cards.import_state(card_state)
	check(CARDS.dropped_receipts(cards.export_state()) == 0 and cards.source_card_receipts.size() == 1, "a loaded save writes only the kept row, so the backup check runs once")
	print("CAPPED_HISTORY_COMPACTION_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
