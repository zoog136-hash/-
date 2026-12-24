extends "res://tests/original_proc_main_base.gd"
## 변신, 마법인형 and 성물 fusion on the original 523 rows, actual Main:
## - results (success and failure) are the BuffCardSourceView.IsMergeOut cards
##   of the grade only; packs still draw every registered card;
## - every card is material, also the 338 that never come out of a fusion, for a
##   fusion and for 스킬 각성 growth; a copy held for a quest or a locked card is not;
## - 합성 확률 lists what the fusion draws from, and the window counts the same;
## - an existing save opens unchanged and its cards are material at once.
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_card_fusion_window.gd")
const LOCKS = preload("res://scripts/cards/card_lock523.gd")
const GROWTH = preload("res://scripts/cards/skill_awakening_growth.gd")
const DECKS: Dictionary = {"변신":1, "마법인형":2, "성물":98}
const GRADE_IDS: Dictionary = {"일반":1, "고급":2, "희귀":3, "영웅":4, "전설":5, "신화":32, "유일":52}
var engine: RefCounted
var out: Dictionary = {} # category -> grade -> {original card ID: true}

func job() -> String: return "기사"
func marker() -> String: return "RULES523_FUSION"

func cases() -> void:
	engine = world.card_draw_fusion
	engine.import_state({})
	results()
	packs_are_unchanged()
	materials()
	growth_material()
	quest_copies()
	window_counts()
	existing_save()

func results() -> void:
	var sizes: Dictionary = {}
	for category: String in CARDS.CATEGORIES:
		out[category] = {}
		for grade: String in CARDS.GRADES:
			var wanted: Dictionary = {}
			for row: Dictionary in SOURCE.related("BuffCard", "BuffCardDeckID", DECKS[category]):
				if int(row.GradeID) == GRADE_IDS[grade] and SOURCE.row("BuffCardSourceView", int(row.ID)).get("IsMergeOut") == true: wanted[int(row.ID)] = true
			out[category][grade] = wanted
			sizes[category + " " + grade] = wanted.size()
	evidence["results"] = sizes
	check([sizes["변신 희귀"], sizes["변신 영웅"], sizes["마법인형 영웅"], sizes["성물 영웅"], sizes["변신 신화"], sizes["마법인형 신화"], sizes["성물 신화"]] == [70, 40, 16, 10, 1, 1, 1], "the original result counts: %s" % sizes)
	for category: String in CARDS.CATEGORIES:
		var ids: Dictionary = {}
		for record: Dictionary in world.catalog_db[category]: ids[CARDS.card_id(record)] = int(record.source_card_id)
		for grade: String in CARDS.FUSION_NEXT:
			var label: String = category + " " + grade
			var target: String = CARDS.FUSION_NEXT[grade]
			var listed: Dictionary = {}
			for card: Dictionary in WINDOW.fusion_target(engine, category, grade).cards: listed[int(card.record.source_card_id)] = true
			check(not listed.is_empty() and listed == out[category][target], "%s: 합성 확률 lists the %d cards of the original, not %d" % [label, out[category][target].size(), listed.size()])
			var material: String = str(engine.pools[category][grade][0].id)
			engine.owned[category][material] = true
			var wrong: Dictionary = {}
			var wins: int = 0
			engine.rng.seed = 523
			for attempt: int in 600:
				engine.spare[category] = {material:4}
				var made: Dictionary = engine.fuse(category, grade)
				if not made.get("ok", false):
					wrong[made.get("error")] = true
					break
				wins += int(made.success)
				if not out[category][target if made.success else grade].has(ids.get(made.result.id, 0)): wrong[made.result.name] = true
			check(wrong.is_empty(), "%s: 600 fusions give IsMergeOut cards only: %d others %s" % [label, wrong.size(), wrong.keys().slice(0, 4)])
			var chance: float = CARDS.FUSION_WEIGHTS[grade] / 10000.0
			check(absf(wins - 600.0 * chance) <= 5.0 * sqrt(600.0 * chance * (1.0 - chance)), "%s: the chance stays %.0f%%: %d of 600" % [label, chance * 100.0, wins])

## The base engine alone draws the same cards from the same rolls.
func packs_are_unchanged() -> void:
	var plain := CARDS.new()
	plain.configure(world.catalog_db)
	var same: bool = true
	var barred: int = 0
	for category: String in CARDS.CATEGORIES:
		for grade: String in CARDS.GRADES:
			for index: int in plain.pools[category][grade].size():
				same = same and plain.pools[category][grade][index].id == engine.pools[category][grade][index].id
				barred += int(plain.pools[category][grade][index].record.source_merge_out_disabled)
		plain.owned[category] = {}
		engine.owned[category] = {}
		for value: int in 200:
			plain.rng.seed = value
			engine.rng.seed = value
			same = same and plain.draw_pack(category) == engine.draw_pack(category)
	check(same and barred == 320, "packs draw as before, %d cards that no fusion gives among them" % barred)

## Each card of the three decks alone pays its fusion.
func materials() -> void:
	var refused: Array = []
	var barred: int = 0
	var top: int = 0
	for category: String in CARDS.CATEGORIES:
		var seen: Dictionary = {}
		for record: Dictionary in world.catalog_db[category]:
			var identity: String = CARDS.card_id(record)
			if seen.has(identity) or not CARDS.GRADES.has(record.grade): continue
			seen[identity] = true
			barred += int(record.source_merge_out_disabled)
			if record.grade == "유일":
				top += int(record.source_merge_out_disabled)
				continue
			var need: int = CARDS.FUSION_MATERIALS[record.grade]
			for picked: bool in [false, true]:
				var chosen: Array[String] = []
				if picked:
					for copy: int in need: chosen.append(identity)
				engine.owned[category] = {identity:true}
				engine.spare[category] = {identity:need}
				if engine.spare_count(category, record.grade) != need or not engine.fuse(category, record.grade, false, chosen).get("ok", false) or int(engine.spare[category].get(identity, 0)) > 1 or engine.owned[category].get(identity) != true: refused.append(record.name)
	check(barred == 338 and refused.is_empty(), "%d cards never come out of a fusion (%d of them 유일), all others are material: %d refused %s" % [barred, top, refused.size(), refused.slice(0, 5)])
	# The 합 성 button's receiver, with 데스나이트(불).
	var cards: Array = world.catalog_db["변신"].filter(func(record: Dictionary) -> bool: return record.name == "데스나이트(불)" and record.source_merge_out_disabled)
	if not check(not cards.is_empty(), "데스나이트(불)"): return
	var identity: String = CARDS.card_id(cards[0])
	engine.owned["변신"] = {identity:true}
	engine.spare["변신"] = {identity:CARDS.FUSION_MATERIALS[cards[0].grade]}
	# The fusions above filled the goal count: until its reward is received the
	# game fuses nothing and keeps the cards (도움말 3).
	engine.pity["변신"][cards[0].grade] = engine.PITY_LIMIT
	world._on_card_fusion_requested("변신", cards[0].grade)
	check(int(engine.spare["변신"].get(identity, 0)) == CARDS.FUSION_MATERIALS[cards[0].grade] and engine.owned["변신"].size() == 1, "nothing fuses while a goal reward waits: %s" % world.hud.message_label.text)
	engine.pity["변신"][cards[0].grade] = 0
	world._on_card_fusion_requested("변신", cards[0].grade)
	check(int(engine.spare["변신"].get(identity, 0)) == 0 and engine.owned["변신"].size() == 2, "four spare 데스나이트(불) fuse in the running game: %s" % world.hud.message_label.text)
	world.hud._close_workspace()

func growth_material() -> void:
	var core: RefCounted = world.skill_awakening.core
	var refused: Dictionary = {}
	var tried: int = 0
	for identity: String in core.cards:
		var card: Dictionary = core.cards[identity]
		if not card.source_card.get("IsNoMergeOut", false) or not core.eligibility(identity).ok: continue
		tried += 1
		var made: Dictionary = GROWTH._material(core, {"owned":{card.category:{identity:true}}, "spare":{card.category:{identity:1}}}, card, identity)
		if not made.ok: refused[made.code] = int(refused.get(made.code, 0)) + 1
	check(tried > 100 and refused.is_empty(), "%d cards that never come out of a fusion are growth material: %s refused" % [tried, refused])

func held_receipt(identity: String, token: String) -> Dictionary:
	return {"origin":"quest_current523", "category":"변신", "identity":identity, "quest_use_token":token.repeat(64), "quest_option_feed_hold":1,
		"quest_option_feed_policy":"TWILIGHT_host_hold_until_option_owner_verified", "source_sha256":"d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832",
		"item_pack_sha256":"9cff91f07850257accd3886b5696fd341c4f8e0cd73a2d632a076749c2d5c299"}

func barred_card(grade: String) -> Dictionary:
	return engine.pools["변신"][grade].filter(func(card: Dictionary) -> bool: return card.record.source_merge_out_disabled)[0]

func quest_copies() -> void:
	var identity: String = barred_card("희귀").id
	engine.owned["변신"] = {identity:true}
	engine.spare["변신"] = {identity:5}
	engine.source_card_receipts = [held_receipt(identity, "a"), held_receipt(identity, "b")]
	var before: Dictionary = engine.export_state()
	var chosen: Array[String] = [identity, identity, identity, identity]
	check(engine.spare_count("변신", "희귀") == 3 and not engine.fuse("변신", "희귀").ok and not engine.fuse("변신", "희귀", false, chosen).ok and engine.export_state() == before, "two of five copies held for a quest: three are material, nothing spent")
	engine.spare["변신"][identity] = 6
	check(engine.fuse("변신", "희귀", false, chosen).ok and engine.spare["변신"][identity] == 2 and engine.spare_count("변신", "희귀") <= 1, "with four free copies the fusion leaves the held ones")

func window_counts() -> void:
	var held: String = barred_card("희귀").id
	engine.owned["변신"] = {held:true}
	engine.spare["변신"] = {held:6}
	for entry: Dictionary in engine.pools["변신"]["고급"]:
		engine.owned["변신"][entry.id] = true
		engine.spare["변신"][entry.id] = 1
	world._update_hud()
	world.hud.open_card_fusion("변신")
	var window: RefCounted = world.hud.original_main_ui_controller.feature_window("card_fusion")
	if not check(window != null and window.is_open(), "the original card fusion window"): return
	check(window._available("희귀") == 4 and window._available("고급") == engine.pools["변신"]["고급"].size() and window._available("고급") == engine.spare_count("변신", "고급"), "the window counts what the fusion takes: %d, %d" % [window._available("희귀"), window._available("고급")])
	LOCKS.set_locked(world, "변신", held, true)
	check(window._available("희귀") == 0, "a locked card stays out of the material: %d" % window._available("희귀"))
	LOCKS.set_locked(world, "변신", held, false)
	window._select_filter("희귀")
	window._auto_register()
	check(window._registered == [held, held, held, held] and window._can_fuse(), "카드 자동 등록 takes the free copies: %d" % window._registered.size())
	world.hud._close_workspace()
	engine.source_card_receipts = []

## The save holds no new field; cards an older version refused are material.
func existing_save() -> void:
	engine.import_state({})
	var identity: String = barred_card("영웅").id
	engine.owned["변신"] = {identity:true}
	engine.spare["변신"] = {identity:4}
	var fields: Array = engine.export_state().keys()
	check(world._save_game(true) == OK, "saved")
	var path: String = world.save_path()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).card_draw_fusion
	check(fields.all(func(key: String) -> bool: return key in ["version", "source_card_receipts", "owned", "pending_acquisition_confirmation", "spare", "pity", "preserved_unmapped_collection", "source_fusion_point_lanes"]), "no new save field: %s" % [fields])
	var fresh: RefCounted = engine.get_script().new()
	fresh.configure(world.catalog_db)
	fresh.import_state(saved)
	check(fresh.owned["변신"] == {identity:true} and fresh.spare["변신"] == {identity:4} and JSON.parse_string(JSON.stringify(fresh.export_state())) == saved, "the save opens unchanged")
	check(fresh.spare_count("변신", "영웅") == 4 and fresh.fuse("변신", "영웅").ok, "and its four copies are material at once")
