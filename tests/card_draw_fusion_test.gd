extends SceneTree

const RULES = preload("res://scripts/cards/card_fusion523.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CARD_DRAW_FUSION_FAIL: " + label)

func _fixture() -> Dictionary:
	var catalog: Dictionary = {}
	for category: String in RULES.CATEGORIES:
		var cards: Array = []
		for grade: String in RULES.GRADES:
			for index: int in range(24):
				cards.append({
					"sourceId": "%s-%s-%d" % [category, grade, index],
					"name": "%s %s 카드 %d" % [category, grade, index],
					"grade": grade, "type": "test"
				})
		catalog[category] = cards
	return catalog

func _check_registered_fusion() -> void:
	var model = RULES.new()
	var category: String = "변신"
	var other: String = "source:변신-고급-0"
	var selected: String = "source:변신-고급-9"
	var catalog: Dictionary = _fixture()
	model.configure(catalog)
	model.owned[category] = {other:true,selected:true}
	model.spare[category] = {other:12,selected:8}
	var registered: Array[String] = []
	registered.resize(8)
	registered.fill(selected)
	var rng_before: int = model.rng.state
	var before: Dictionary = model.export_state()
	var invalid: Array[String] = registered.duplicate()
	invalid[7] = "source:변신-희귀-0"
	_check(not model.fuse_many(category,"고급",2,false,invalid).ok and model.export_state()==before and model.rng.state==rng_before,
		"an invalid second group never spends the first group or rolls")
	var rolled: Dictionary = model.fuse_many(category,"고급",2,false,registered)
	_check(rolled.ok and rolled.consumed==8 and model.owned[category][selected],"registered batch spends eight duplicates and retains the first copy")
	_check(int(model.spare[category].get(selected,0))<=2 and int(model.spare[category][other])>=12,
		"unregistered duplicates remain even when they are earlier in the catalog")

func _run() -> void:
	_check_registered_fusion()
	var total_weight: int = 0
	for grade: String in RULES.DRAW_ORDER:
		total_weight += int(RULES.DRAW_WEIGHTS[grade])
	_check(total_weight == 10000, "fixed 10,000-weight draw table")
	_check(RULES.DRAW_WEIGHTS == {"고급": 9359, "희귀": 550, "영웅": 90, "전설": 1}, "agreed draw probabilities")
	_check(RULES.FUSION_WEIGHTS == {"일반": 3500, "고급": 1700, "희귀": 1200, "영웅": 1100, "전설": 1100, "신화": 10000}, "agreed fusion probabilities")
	_check(RULES.FUSION_MATERIALS["전설"] == 2 and RULES.FUSION_MATERIALS["영웅"] == 4, "fusion recipe counts")
	var rules = RULES.new()
	rules.configure(_fixture())
	_check(rules.export_state().source_card_receipts == [], "the empty source receipt array is still exported")
	rules.source_card_receipts = [{"card_id":123,"nested":{"source_quantity":1}}]
	var receipt_snapshot: Dictionary = rules.export_state()
	receipt_snapshot.source_card_receipts[0].nested.source_quantity = 9
	_check(rules.source_card_receipts[0].nested.source_quantity == 1,
		"export copies nested source receipts without sharing live save data")
	rules.source_card_receipts.clear()
	# Only quest-issued rows are kept (quest_reserved_spare reads them); other
	# grant rows were never read and an older save drops them once on load.
	var quest_row: Dictionary = {"origin":"quest_current523","card_id":7.0,"category":"변신","identity":"x","quest_use_token":"t"}
	var old_state: Dictionary = {"source_card_receipts":[{"kind":"source523_fusion_point_reward","card_id":5}, quest_row, "bad", {"approximation":"TWILIGHT_BAG_TEST_CARD_REWARD"}]}
	_check(RULES.dropped_receipts(old_state) == 3 and RULES.dropped_receipts({"source_card_receipts":[quest_row]}) == 0 and RULES.dropped_receipts({}) == 0,
		"an older save reports the receipt rows this version drops")
	var trimmed = RULES.new()
	trimmed.configure(_fixture())
	trimmed.import_state(old_state)
	_check(trimmed.source_card_receipts.size() == 1 and trimmed.source_card_receipts[0].origin == "quest_current523" and trimmed.source_card_receipts[0].card_id is int and quest_row.card_id is float,
		"load keeps only quest rows, normalizes their integers and leaves the input untouched")
	rules.rng.seed = 81495
	var counts: Dictionary = {"고급": 0, "희귀": 0, "영웅": 0, "전설": 0}
	var seen_common: Dictionary = {}
	# Enough seeded rolls to exercise even the 0.01% tier, without asserting
	# statistically impossible exact counts or relying on unknown game art.
	for batch: int in range(20000):
		var result: Dictionary = rules.draw_pack("변신")
		if not bool(result.get("ok", false)):
			_check(false, "valid pack must draw")
			break
		var cards: Array = result.get("results", []) as Array
		if cards.size() != 11:
			_check(false, "every pack has 11 cards")
			break
		for raw: Variant in cards:
			var card: Dictionary = raw as Dictionary
			var grade: String = str(card.get("grade", ""))
			if not counts.has(grade):
				_check(false, "draw outside fixed rarity table")
				continue
			counts[grade] = int(counts[grade]) + 1
			if grade == "고급":
				seen_common[str(card.get("id", ""))] = true
	_check(absf(float(counts["고급"]) / 220000.0 - 0.9359) < 0.012, "common-tier draw frequency")
	_check(absf(float(counts["희귀"]) / 220000.0 - 0.055) < 0.007, "rare-tier draw frequency")
	_check(absf(float(counts["영웅"]) / 220000.0 - 0.009) < 0.003, "hero-tier draw frequency")
	_check(int(counts["전설"]) > 0 and int(counts["전설"]) < 100, "legendary tier attainable")
	_check(seen_common.size() == 24, "uniform common pool includes every source ID")
	_check((rules.export_state()["owned"] as Dictionary).get("성물", {}).is_empty(), "categories are independent")
	_check((rules.export_state()["owned"] as Dictionary).get("마법인형", {}).is_empty(), "dolls are independent")

	var a = RULES.new()
	var b = RULES.new()
	a.configure(_fixture())
	b.configure(_fixture())
	a.rng.seed = 12345
	b.rng.seed = 12345
	_check(a.draw_pack("성물") == b.draw_pack("성물"), "seeded reproducible equal-weight draws")
	_check(int(a.category_totals("성물").get("total", -1)) == 11, "first eleven cards recorded as total ownership")
	_check(int(a.category_totals("변신").get("total", -1)) == 0, "first draw never affects another card category")
	_check(bool(a.draw_cards("성물", 1).get("ok", false)), "second single draw succeeds")
	_check(int(a.category_totals("성물").get("total", -1)) == 12, "every awarded card increases total by one, even duplicates")
	var owned_reload = RULES.new()
	owned_reload.configure(_fixture())
	owned_reload.import_state(a.export_state())
	_check(owned_reload.category_totals("성물") == a.category_totals("성물"), "save/load preserves total and spare counts")
	_check(a.draw_pack("아이템").get("ok", false) == false, "non-card categories fail closed")

	var incomplete: Dictionary = _fixture()
	var relics: Array = incomplete["성물"] as Array
	for index: int in range(relics.size() - 1, -1, -1):
		if str((relics[index] as Dictionary).get("grade", "")) == "전설":
			relics.remove_at(index)
	var blocked = RULES.new()
	blocked.configure(incomplete)
	_check(not blocked.can_draw("성물"), "missing grade does not redistribute weights")
	_check(not bool(blocked.draw_pack("성물").get("ok", true)), "missing grade aborts whole pack")
	_check((blocked.export_state()["owned"] as Dictionary).get("성물", {}).is_empty(), "failed pack does not grant cards")

	# Duplicate copies are consumable; the first unlocked card is not.
	var fusion = RULES.new()
	fusion.configure(_fixture())
	fusion.rng.seed = 55
	var common_id: String = "source:변신-고급-0"
	fusion.import_state({
		"owned": {"변신": {"source:변신-고급-0": true}},
		"spare": {"변신": {"source:변신-고급-0": 4}},
		"pity": {}
	})
	_check(fusion.spare_count("변신", "고급") == 4, "four duplicate materials imported")
	_check(fusion.total_count("변신", common_id) == 5, "catalog displays 1 permanent plus 4 duplicates")
	_check(int(fusion.category_totals("변신").get("total", 0)) == 5, "category summary includes permanent unlock")
	_check(fusion.total_count("마법인형", common_id) == 0, "same card ID cannot leak between categories")
	var fused: Dictionary = fusion.fuse("변신", "고급")
	_check(bool(fused.get("ok", false)), "valid fusion resolves")
	_check(int(fused.get("consumed", 0)) == 4, "four duplicates consumed")
	_check(bool((fusion.export_state()["owned"] as Dictionary)["변신"].get(common_id, false)), "base unlock survives fusion")
	var gain: int = 1 if str(fused.get("to_grade", "")) == "고급" and not bool((fused.get("result", {}) as Dictionary).get("new", false)) else 0
	_check(fusion.spare_count("변신", "고급") == gain, "material debit and failed-result return are exact")
	_check(int(fusion.category_totals("변신").get("total", 0)) == 2, "four spent and one returned produce two remaining cards")
	_check(fusion.total_count("변신", common_id) >= 1, "permanent unlock survives material spending")
	var snapshot: Dictionary = fusion.export_state()
	_check(not bool(fusion.fuse("변신", "고급").get("ok", true)), "insufficient duplicates rejected")
	_check(fusion.export_state() == snapshot, "rejected fusion never spends materials")
	var restored = RULES.new()
	restored.configure(_fixture())
	restored.import_state(snapshot)
	_check(restored.export_state() == snapshot, "card ownership and counters save round-trip")

	# BuffCardRuleMergeView: grades 3/4/5 have RewardFailPoint 20 and
	# OnFailReward. A failure earns one original point; no local random card
	# is added, and the 20-point reward is only paid by the verified lane.
	var pity_case = RULES.new()
	pity_case.configure(_fixture())
	pity_case.rng.seed = 90816
	var rare_id: String = "source:마법인형-희귀-0"
	pity_case.import_state({
		"owned": {"마법인형": {"source:마법인형-희귀-0": true}},
		"spare": {"마법인형": {"source:마법인형-희귀-0": 200}},
		"pity": {"마법인형": {"희귀": 19}}
	})
	_check(int(pity_case.export_state()["pity"]["마법인형"]["희귀"]) == 19, "older local count is kept")
	var encountered_failure: bool = false
	for attempt: int in range(10):
		var sample: Dictionary = pity_case.fuse("마법인형", "희귀")
		if not bool(sample.get("ok", false)):
			break
		if not bool(sample.get("success", true)):
			encountered_failure = true
			_check((sample.get("pity_reward", {}) as Dictionary).is_empty(), "failure adds no local random card")
			_check(int(sample.get("pity_progress", -1)) == 20, "failure earns one original point")
			_check(pity_case.original_points_active("마법인형", "희귀") and pity_case.can_claim_original_points("마법인형", "희귀"), "20 points wait for the original reward claim")
			_check(pity_case.claim_original_points("마법인형", "희귀") and int(pity_case.export_state()["pity"]["마법인형"]["희귀"]) == 0, "claim spends 20 points")
			break
	_check(encountered_failure, "pity test reached a failure")
	var legend_case = RULES.new()
	legend_case.configure(_fixture())
	legend_case.rng.seed = 7
	legend_case.import_state({
		"owned": {"변신": {"source:변신-전설-0": true}},
		"spare": {"변신": {"source:변신-전설-0": 200}},
		"pity": {}
	})
	var legend_failed: bool = false
	for attempt: int in range(20):
		var legend: Dictionary = legend_case.fuse("변신", "전설")
		if not bool(legend.get("ok", false)): break
		if not bool(legend.get("success", true)):
			legend_failed = true
			_check(int(legend.get("pity_progress", -1)) == 1, "legend failure earns an original point (RewardFailPoint 20)")
			break
	_check(legend_failed, "legend test reached a failure")
	var common_case = RULES.new()
	common_case.configure(_fixture())
	common_case.rng.seed = 11
	common_case.import_state({
		"owned": {"변신": {"source:변신-일반-0": true}},
		"spare": {"변신": {"source:변신-일반-0": 200}},
		"pity": {}
	})
	for attempt: int in range(10):
		var plain: Dictionary = common_case.fuse("변신", "일반")
		if not bool(plain.get("ok", false)): break
		if not bool(plain.get("success", true)):
			_check(int(plain.get("pity_progress", -1)) == 0 and not common_case.original_points_active("변신", "일반"), "common grade has no fail point in the original")
			break

	var myth = RULES.new()
	myth.configure(_fixture())
	var myth_id: String = "source:성물-신화-0"
	myth.import_state({
		"owned": {"성물": {"source:성물-신화-0": true}},
		"spare": {"성물": {"source:성물-신화-0": 4}},
		"pity": {}
	})
	var top: Dictionary = myth.fuse("성물", "신화")
	_check(bool(top.get("ok", false)) and bool(top.get("success", false)), "configured mythic fusion is guaranteed")
	_check(str(top.get("to_grade", "")) == "유일", "mythic result is unique tier")

	var corrupted = RULES.new()
	corrupted.configure(_fixture())
	corrupted.import_state({
		"owned": {"변신": {"unknown": true}},
		"spare": {"변신": {"unknown": 999}},
		"pity": {"변신": {"희귀": 999}}
	})
	_check((corrupted.export_state()["owned"] as Dictionary)["변신"].is_empty(), "unknown identities rejected")
	_check(corrupted.spare_count("변신", "희귀") == 0, "invalid materials rejected")
	_check(int((corrupted.export_state()["pity"] as Dictionary)["변신"]["희귀"]) == 19, "corrupt pity clamped")
	corrupted.import_state({})
	_check(corrupted.spare_count("변신", "희귀") == 0, "old save defaults to empty card inventory")

	# Full-playtest grant includes all seven grades of all three categories and
	# enough duplicate materials for fusion without touching the permanent card.
	var playtest = RULES.new()
	playtest.configure(_fixture())
	var playtest_counts: Dictionary = playtest.grant_full_collection_for_playtest(10)
	for category: String in RULES.CATEGORIES:
		var expected: int = (playtest.known_ids[category] as Dictionary).size()
		_check(int(playtest_counts.get(category, 0)) == expected, "playtest catalog count " + category)
		_check(int(playtest.category_totals(category).get("unique", -1)) == expected, "playtest all owned " + category)
		_check(int(playtest.category_totals(category).get("spare", -1)) == expected * 10, "playtest duplicates " + category)
		_check(playtest.spare_count(category, "신화") == 240, "playtest mythic fusion materials " + category)
	var seeded_state: Dictionary = playtest.export_state()
	playtest.grant_full_collection_for_playtest(10)
	_check(playtest.export_state() == seeded_state, "playtest grant is idempotent")
	var playtest_reload = RULES.new()
	playtest_reload.configure(_fixture())
	playtest_reload.import_state(seeded_state)
	_check(playtest_reload.export_state() == seeded_state, "playtest cards use normal save schema")
	_check(bool(playtest.fuse("변신", "고급").get("ok", false)), "playtest fusion can consume duplicates")
	_check(int(playtest.category_totals("변신").get("unique", -1)) == (playtest.known_ids["변신"] as Dictionary).size(), "fusion does not lose unlocked cards")
	_check_like_engine()
	_finish()

## A scratch engine configured like the live one draws and saves exactly as one
## configured from the catalog, and leaves the live engine alone.
func _check_like_engine() -> void:
	var catalog: Dictionary = _fixture()
	var live = RULES.new()
	live.configure(catalog)
	live.rng.seed = 11
	live.draw_cards("변신", 1)
	var state: Dictionary = live.export_state()
	var full = RULES.new()
	full.configure(catalog)
	var like = RULES.new()
	like.configure_like(live, catalog)
	_check(like.pools == full.pools and like.known_ids == full.known_ids and like.source_merge_blocked == full.source_merge_blocked and like.fusion_pools == full.fusion_pools, "the same tables as a full configure")
	_check(like.export_state() == full.export_state(), "the same empty state as a full configure")
	full.import_state(state)
	like.import_state(state)
	full.rng.seed = 23
	like.rng.seed = 23
	_check(JSON.stringify(full.draw_pack("변신")) == JSON.stringify(like.draw_pack("변신")) and full.export_state() == like.export_state(), "the same cards and state after a draw")
	_check(live.export_state() == state, "the live engine is untouched")
	var pools: Dictionary = live.pools.duplicate(true)
	like.configure({})
	_check(live.pools == pools and not (live.known_ids["변신"] as Dictionary).is_empty(), "configuring the scratch engine again leaves the live tables")
	var extra: Dictionary = {"sourceId":"added", "name":"추가 카드", "grade":RULES.GRADES[0], "type":"test"}
	catalog["변신"].append(extra)
	like.configure_like(live, catalog)
	_check((like.known_ids["변신"] as Dictionary).has(RULES.card_id(extra)), "a card added to the catalog is seen")
	var other: Dictionary = _fixture()
	other["변신"].resize(3)
	like.configure_like(live, other)
	_check((like.known_ids["변신"] as Dictionary).size() == 3, "another catalog is configured in full")

func _finish() -> void:
	print("CARD_DRAW_FUSION_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	if failures.is_empty():
		print("CARD_DRAW_FUSION_OK %d checks" % checks)
		quit(0)
	else:
		print("CARD_DRAW_FUSION_FAILED %d/%d: %s" % [failures.size(), checks, ", ".join(failures)])
		quit(1)
