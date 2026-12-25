extends SceneTree
## Two rules built from original rows, on actual Main:
##  - 혈맹 레이드 등급 보상: ClanRaidRankGrade (MinPercent 0) ->
##    ClanRaidRankGradeReward -> the "토벌 상자 (S)" of each raid is given once
##    a week and raid (Monday 05:10) beside the emblem, waits when it cannot be
##    given, and opens. A raid is cleared once a week (2026-12-25); the week of
##    the box still holds in a save from before that (unmarked()).
##  - 회상의 촛불 #1122: one candle returns every invested point (elixir points
##    too) to 보너스 스탯 and restores Class.InitStat*, in one save, from the
##    bag and from 스탯 초기화 of the stat window; no point is ever lost.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
const CLAN = preload("res://scripts/clan523/clan523.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const WALLETS = preload("res://scripts/loot/currency_drops.gd")
const CANDLE := 1122
## Monday 2027-01-04 05:10 KST.
const MONDAY := 1799007000
const STATS := ["str","dex","con","int","wis","cha"]
## ClanRaidClass -> the grade S box (ItemClass).
const BOXES := {1:372478,32:372538,42:372598,74:372658,93:372718,121:372778,133:372838}
## A grade S box gives the same amount of each production coin (명예, 변신 제작,
## 마법인형 제작, 성물 제작): LuckyBagEntityView.
const CONTENTS := [3631, 3242, 3252, 246058]
const AMOUNTS := {1:3000,32:4000,42:6000,74:12000,93:20000,121:25000,133:30000}
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_NEWRULES_FAIL: ", label)
	return ok

func run() -> void:
	var ran: bool = PRESENCE.definitions()
	if ran:
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "요정"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world.background_save_enabled = false
			world._clear_monsters()
			raid_boxes()
			await stat_reset()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_NEWRULES_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "raid boxes and stat reset on actual Main")))
	quit(0 if failures.is_empty() else 1)

func held(item_id: int) -> int:
	var total: int = 0
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == item_id: total += int(STACK.proof(world, uid).get("remaining", 0))
	return total

func balance(item_id: int) -> int:
	return int(world.inventory.get(WALLETS.WALLET_ITEM_CLASS_IDS.find_key(item_id), 0))

func reference(item_id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == item_id: return str(world.item_instances[uid].name) + "@@@" + uid
	return ""

func reload() -> void:
	world._load_game(true)
	for i: int in 3: await process_frame

func refuse(_path: String, _payload: Dictionary) -> Error: return ERR_CANT_CREATE

# --------------------------------------------------------------- clan raid

func raid_boxes() -> void:
	RAID.reset_cache()
	var data: Dictionary = RAID.definition()
	if not check(data.get("ok", false), "original raid rows"): return
	var raid: Object = world.ai_users.raid
	var clan: Object = world.clan523
	clan.import_state({"schema":1,"name":"검증","created_at":1,"experience":1,"day":1,"week":1,"donations":{},"day_points":{},"week_points":0,"weekly_claimed":[]})
	if not check(clan.has_clan(), "a local clan: " + str(clan.problem)): return
	var opened: Dictionary = {}
	for id: int in BOXES:
		# The rows themselves: grade with MinPercent 0, its item reward.
		var grade: Array = SOURCE.related("ClanRaidRankGrade", "ClanRaidClassID", id).filter(func(row: Dictionary) -> bool: return int(row.MinPercent) == 0)
		var rows: Array = SOURCE.related("ClanRaidRankGradeReward", "ClanRaidRankGradeID", int(grade[0].ID)).map(func(row: Dictionary) -> Dictionary: return SOURCE.row("Reward", int(row.RewardID)))
		rows = rows.filter(func(row: Dictionary) -> bool: return int(row.RewardTypeID) == 2)
		check(grade.size() == 1 and int(grade[0].ClanRaidRankGradeTypeID) == 8 and rows.size() == 1 and int(rows[0].RewardClassID) == BOXES[id] and int(rows[0].Amount) == 1, "raid %d: grade S gives one box %d" % [id, BOXES[id]])
		var emblem: int = int(RAID._top(RAID.raid_row(id)).class_id)
		clear(raid, id)
		if not check(held(BOXES[id]) == 1 and held(emblem) == 1, "raid %d: one clear gives one box and one emblem (%d, %d)" % [id, held(BOXES[id]), held(emblem)]): continue
		check(not raid._finish(true, "").ok and held(BOXES[id]) == 1, "raid %d: the finished clear pays nothing again" % id)
		world._load_game(true)
		clan = world.clan523
		check(held(BOXES[id]) == 1 and int(clan.state.raid.clears[str(id)]) == 1 and not clan.state.raid.has("pending_rewards") and not raid.claim_reward(id).ok, "raid %d: a reload keeps one box and owes nothing" % id)
		var before: Array = CONTENTS.map(balance)
		var result: Dictionary = STACK.try_use(world, reference(BOXES[id]).get_slice("@@@", 0), reference(BOXES[id]).get_slice("@@@", 1))
		var gained: Array = range(CONTENTS.size()).map(func(i: int) -> int: return balance(CONTENTS[i]) - before[i])
		check(result.get("ok", false) and held(BOXES[id]) == 0 and gained.all(func(amount: int) -> bool: return amount == AMOUNTS[id]), "raid %d: the box opens and gives its four rows %s: %s" % [id, gained, result.get("message", result.get("reason", ""))])
		opened[id] = str(result.get("message", ""))
	evidence["opened"] = opened
	weekly_boxes(raid)
	# A failed result save pays nothing; the retry pays once. (A new week.)
	world.ai_users.state.now_override = MONDAY + 14 * 86400
	clan = world.clan523
	var marked: Dictionary = clan.state.raid.box_weeks.duplicate(true)
	world.equipment_collections.test_save_writer = refuse
	clear(raid, 1)
	check(held(BOXES[1]) == 0 and not raid.active().is_empty(), "a refused save gives no box")
	check(clan.state.raid.box_weeks == marked and not raid._box_taken(RAID.raid_row(1), raid.now()), "a refused save marks no week")
	world.equipment_collections.test_save_writer = Callable()
	check(raid._finish(true, "").ok and held(BOXES[1]) == 1, "the retry gives one box")
	# Both rewards of a clear may wait; an older save owes only the emblem.
	var row: Dictionary = RAID.raid_row(1)
	var emblem_key: String = RAID.reward_key(row)
	var box_key: String = "1/%d/%d/1/1" % [int(row.get("grade_box", {}).get("reward_id", 0)), BOXES[1]]
	var state: Dictionary = clan.export_state()
	state.raid.clears = {"1":1}
	state.raid.pending_rewards = {emblem_key:1}
	check(CLAN.validate(state).is_empty(), "an older save that owes the emblem opens")
	state.raid.pending_rewards = {emblem_key:1, box_key:1}
	check(CLAN.validate(state).is_empty(), "one clear can owe the emblem and the box")
	clan.import_state(state)
	var emblems: int = held(int(RAID._top(row).class_id))
	check(raid.snapshot().raids.filter(func(entry: Dictionary) -> bool: return int(entry.id) == 1)[0].pending == 2, "the raid page shows two waiting rewards")
	check(raid.claim_reward(1).ok and raid.claim_reward(1).ok and not raid.claim_reward(1).ok and held(BOXES[1]) == 2 and held(int(RAID._top(row).class_id)) == emblems + 1, "받기 gives each waiting reward once")
	world._load_game(true)
	check(held(BOXES[1]) == 2 and not world.clan523.state.raid.has("pending_rewards"), "and a reload owes nothing")
	state.raid.pending_rewards = {box_key:2}
	check(not CLAN.validate(state).is_empty(), "never more boxes than clears")
	world.ai_users.state.now_override = -1

## A save from before 2026-12-25: it knows the week of the box, not of the clear.
func unmarked() -> void:
	world.clan_raid_account.import_state({})

## One box a week and raid.
func weekly_boxes(raid: Object) -> void:
	var clock: Object = world.ai_users.state
	var emblem: int = int(RAID._top(RAID.raid_row(1)).class_id)
	var base: int = held(emblem)
	var page: Callable = func(id: int) -> Dictionary: return raid.snapshot().raids.filter(func(entry: Dictionary) -> bool: return int(entry.id) == id)[0]
	check(Time.get_datetime_string_from_unix_time(MONDAY + 9 * 3600) == "2027-01-04T05:10:00" and Time.get_datetime_dict_from_unix_time(MONDAY + 9 * 3600).weekday == Time.WEEKDAY_MONDAY, "the test Monday is 05:10 KST")
	check(RAID.week_key(MONDAY) == RAID.week_key(MONDAY + 7 * 86400 - 1) and RAID.week_key(MONDAY) == RAID.week_key(MONDAY - 1) + 7 and RAID.week_key(MONDAY + 7 * 86400) == RAID.week_key(MONDAY) + 7, "a raid week runs from Monday 05:10 to the next Monday 05:10")
	# An older save: clears, but no week recorded.
	var old: Dictionary = world.clan523.export_state()
	old.raid.erase("box_weeks")
	check(CLAN.validate(old).is_empty(), "an older save without the week record opens")
	world.clan523.import_state(old)
	check(world.clan523.export_state() == old, "and is not changed by opening")
	clock.now_override = MONDAY
	check(page.call(1).box_notice == "", "the raid page has no notice before the first clear")
	var first: Dictionary = clear(raid, 1)
	check(first.ok and held(BOXES[1]) == 1 and held(emblem) == base + 1 and not str(first.reason).contains("이번 주"), "the first clear of the week gives the box to an older save: " + str(first.get("reason", "")))
	# The last second of the same week.
	clock.now_override = MONDAY + 7 * 86400 - 1
	var refused: Dictionary = clear(raid, 1)
	check(str(refused.get("reason", "")).contains("실패") and held(BOXES[1]) == 1 and held(emblem) == base + 1 and int(world.clan523.state.raid.clears["1"]) == int(old.raid.clears["1"]) + 1, "a second clear of the week counts for nothing: " + str(refused.get("reason", "")))
	check(page.call(1).cleared and not page.call(32).cleared and page.call(1).box_notice == "" and str(page.call(1).reason).contains("1월 11일(월) 05:10"), "the raid page says when it opens again: " + str(page.call(1).reason))
	unmarked()
	var second: Dictionary = clear(raid, 1)
	evidence["second_clear"] = second.get("reason", "")
	check(second.ok and held(BOXES[1]) == 1 and held(emblem) == base + 2 and int(world.clan523.state.raid.clears["1"]) == int(old.raid.clears["1"]) + 2 and not world.clan523.state.raid.has("pending_rewards"), "after an older save the clear of the week gives the emblem only")
	check(str(second.get("reason", "")).ends_with(" · 이번 주 S등급 보상은 이미 받았습니다"), "and says so: " + str(second.get("reason", "")))
	unmarked()
	check(page.call(1).box_notice == "이번 주 S등급 보상은 이미 받았습니다" and page.call(32).box_notice == "", "the raid page says it before the raid starts, for that raid only")
	var panel: Control = preload("res://scripts/clan523/clan523_manage_panel.gd").new()
	root.add_child(panel)
	panel.configure(world.hud, null, "raids")
	var texts: Array = panel.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	check(texts.filter(func(text: String) -> bool: return text.contains("이번 주 S등급 보상은 이미 받았습니다")).size() == 1 and texts.any(func(text: String) -> bool: return text.contains("매주 월요일 05:10에 초기화됩니다")), "the raid page shows the notice at one raid and the weekly rule")
	panel.free()
	# Another raid has its own week.
	check(clear(raid, 32).ok and held(BOXES[32]) == 1 and held(BOXES[1]) == 1, "another raid gives its own box in the same week")
	world._load_game(true)
	unmarked()
	check(clear(raid, 1).ok and clear(raid, 32).ok and held(BOXES[1]) == 1 and held(BOXES[32]) == 1 and held(emblem) == base + 3, "a reload keeps the week of both raids")
	# Next Monday 05:10, then the clock goes back.
	clock.now_override = MONDAY + 7 * 86400
	check(page.call(1).box_notice == "" and clear(raid, 1).ok and held(BOXES[1]) == 2, "next Monday gives the next box")
	for back: int in [MONDAY + 7 * 86400 - 1, MONDAY, MONDAY - 30 * 86400]:
		clock.now_override = back
		unmarked()
		check(clear(raid, 1).ok and held(BOXES[1]) == 2, "a clock set back to %d gives no second box" % back)
	# A box that waits counts as this week's box.
	var row: Dictionary = RAID.raid_row(42)
	var item: int = int(row.grade_box.class_id)
	var key: String = RAID._pending_key(row, row.grade_box)
	clock.now_override = MONDAY + 7 * 86400
	row.grade_box.class_id = 999999999
	var unknown: String = RAID._pending_key(row, row.grade_box)
	check(clear(raid, 42).ok and held(BOXES[42]) == 0 and int(world.clan523.state.raid.get("pending_rewards", {}).get(unknown, 0)) == 1, "a box that cannot be given waits")
	row.grade_box.class_id = item
	var owed: Dictionary = world.clan523.export_state()
	owed.raid.pending_rewards = {key:1}
	world.clan523.import_state(owed)
	unmarked()
	var again: Dictionary = clear(raid, 42)
	check(again.ok and held(BOXES[42]) == 0 and world.clan523.state.raid.pending_rewards == {key:1} and str(again.reason).ends_with(" · 이번 주 S등급 보상은 수령 대기 중입니다"), "a waiting box is not owed twice in the week: " + str(again.get("reason", "")))
	unmarked()
	check(raid.claim_reward(42).ok and held(BOXES[42]) == 1 and clear(raid, 42).ok and held(BOXES[42]) == 1 and page.call(42).cleared, "received later, it is still this week's box")
	var broken: Dictionary = world.clan523.export_state()
	broken.raid.box_weeks = {"1":"x"}
	check(not CLAN.validate(broken).is_empty(), "a damaged week record is refused")
	# Cleared in the last second of a week, saved after the boundary: the box
	# belongs to the week of the clear, and the new week still has its own.
	clock.now_override = MONDAY + 14 * 86400 - 1
	world.equipment_collections.test_save_writer = refuse
	check(not clear(raid, 74).get("ok", false) and held(BOXES[74]) == 0, "the save of a clear before the boundary is refused")
	world.equipment_collections.test_save_writer = Callable()
	clock.now_override = MONDAY + 14 * 86400
	raid._clock = 0.0
	raid.tick(1.0)
	check(raid.active().is_empty() and held(BOXES[74]) == 1 and int(world.clan523.state.raid.box_weeks["74"]) == RAID.week_key(MONDAY + 7 * 86400), "the retry after Monday 05:10 marks the week of the clear")
	check(clear(raid, 74).ok and held(BOXES[74]) == 2 and clear(raid, 74).ok and held(BOXES[74]) == 2, "and the new week gives one box of its own")
	# The checks after this one count raid 1 from no box.
	for i: int in 2:
		STACK.try_use(world, reference(BOXES[1]).get_slice("@@@", 0), reference(BOXES[1]).get_slice("@@@", 1))
	check(held(BOXES[1]) == 0, "both boxes open")

func clear(raid: Object, id: int) -> Dictionary:
	world.clan523.state["raid"] = world.clan523.state.get("raid", {})
	world.clan523.state.raid["active"] = {"id":id, "started":raid.now(), "deadline":raid.now() + 3600}
	return raid._finish(true, "")

# -------------------------------------------------------------- stat reset

func initial(job: String) -> Dictionary:
	var row: Dictionary = SOURCE.row("Class", CLASSES.JOB_NAMES.find_key(job))
	return {"str":int(row.InitStatStr), "dex":int(row.InitStatDex), "con":int(row.InitStatCon), "int":int(row.InitStatInt), "wis":int(row.InitStatWis), "cha":int(row.InitStatCha)}

func stats() -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS: out[stat] = int(world.get(stat + "_stat"))
	return out

func total() -> int: return int(stats().values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)) + world.stat_points

## A level 80 character that spent `added`, three of them from elixirs.
func invested(job: String, added: Dictionary, free: int) -> void:
	world.job_class = job
	world.level = 80
	var base: Dictionary = initial(job)
	for stat: String in STATS: world.set(stat + "_stat", base[stat] + int(added.get(stat, 0)))
	world.stat_points = free
	world.consumable_service.elixirs_used = 3
	world._update_hud()

func review() -> Node: return world.hud.get_node_or_null("Root/TwilightConfirmation")

func accept() -> void:
	var dialog: Node = review()
	if not check(dialog != null, "the review opens"): return
	if dialog.has_method("_accept"):
		while is_instance_valid(dialog) and not dialog.is_queued_for_deletion(): dialog._accept()
	else: dialog.confirmed.emit()
	for i: int in 3: await process_frame

func cancel() -> void:
	var dialog: Node = review()
	if dialog == null: return
	if dialog.has_method("_cancel"): dialog._cancel()
	else: dialog.queue_free()
	for i: int in 3: await process_frame

func stat_reset() -> void:
	var spent: Dictionary = {"dex":37, "con":6, "wis":2}
	invested("요정", spent, 4)
	check(world._find_catalog_item_record(str(world.source_item_record(CANDLE).name)).get("source_item_class_id") == CANDLE, "the original candle")
	world._activate_inventory_impl(str(world.source_item_record(CANDLE).name), false)
	check(world.stat_points == 4 and review() == null and world.hud.message_label.text.contains("촛불이 부족"), "no candle: refused")
	if not check(INV.commit(world, [{"item_class_id":CANDLE, "amount":4, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}) and held(CANDLE) == 4, "four candles"): return
	var base: Dictionary = initial("요정")
	var before: Dictionary = stats()
	var points: int = total()
	var ref: String = reference(CANDLE)
	check(world.hud.lineage_inventory_ui.item_action_kind(ref) == "사용", "the bag offers 사용 for the candle")
	# 요정: the bag's use first asks 스탯 초기화 or 속성 변경.
	world._activate_inventory_impl(ref, false)
	var choices: Array = world.find_children("*", "OptionButton", true, false).filter(func(node: Node) -> bool: return node.get_window() != root and node.item_count == 2 and node.get_item_text(0) == "스탯 초기화")
	if check(choices.size() == 1 and choices[0].get_item_text(1) == "속성 변경", "요정: 스탯 초기화 or 속성 변경"):
		choices[0].select(1)
		choices[0].get_window().confirmed.emit()
		for i: int in 3: await process_frame
		var view: Node = world.hud.find_child("SpellGroupConversionView", true, false)
		check(view != null and held(CANDLE) == 4 and stats() == before, "속성 변경 opens the existing property page and spends nothing yet")
		if view != null: view.free()
		if world.hud.workspace.visible: world.hud._close_workspace()
		world._activate_inventory_impl(ref, false)
		choices = world.find_children("*", "OptionButton", true, false).filter(func(node: Node) -> bool: return node.get_window() != root and not node.get_window().is_queued_for_deletion() and node.item_count == 2 and node.get_item_text(0) == "스탯 초기화")
		if check(choices.size() == 1, "the choice again"):
			choices[0].select(0)
			choices[0].get_window().confirmed.emit()
			await process_frame
	check(held(CANDLE) == 4 and stats() == before, "nothing is spent before 확인")
	await cancel()
	# A locked candle, then a refused save.
	world.ui_preferences.item_locks[ref] = true
	world._activate_inventory_impl(ref, false)
	check(total() == points and held(CANDLE) == 4 and review() == null and world.hud.message_label.text.contains("잠겨"), "a locked candle is kept")
	world.ui_preferences.item_locks.erase(ref)
	check(world._save_game(true) == OK, "checkpoint")
	var disk: String = FileAccess.get_sha256(world.save_path())
	var hp: int = world.hp
	world.equipment_collections.test_save_writer = refuse
	await press_reset()
	await accept()
	world.equipment_collections.test_save_writer = Callable()
	check(stats() == before and world.stat_points == 4 and world.hp == hp and held(CANDLE) == 4 and FileAccess.get_sha256(world.save_path()) == disk, "a refused save keeps stats, points, candle and file")
	# The save on disk has the format from before this rule: load and reset it.
	await reload()
	check(stats() == before and world.stat_points == 4 and held(CANDLE) == 4, "the older save opens unchanged")
	world.hp = world._effective_max_hp()
	var published: int = int(world.hud.character_state.get("dex", 0))
	world.consumable_service.elixir_stats_used = {"DEX":20} # the most one stat takes
	await press_reset()
	await accept()
	check(stats() == base, "class base stats: %s" % [stats()])
	check(world.stat_points == 4 + 45 and total() == points, "45 spent points come back, none lost: %d" % world.stat_points)
	check(held(CANDLE) == 3 and world.consumable_service.elixirs_used == 3, "one candle; the elixir count stays")
	check(world.consumable_service.elixir_stats_used.is_empty(), "a reset stat can take its elixirs again")
	check(world.hp <= world._effective_max_hp() and int(world.hud.character_state.dex) == published - 37 and int(world.hud.character_state.stat_points) == 49, "the shown stats and HP follow")
	await reload()
	check(stats() == base and world.stat_points == 49 and held(CANDLE) == 3 and world.consumable_service.elixirs_used == 3 and world.consumable_service.elixir_stats_used.is_empty(), "one save holds all of it")
	await press_reset()
	check(review() == null and held(CANDLE) == 3, "nothing invested: refused, candle kept")
	# The points can be spent again through the normal request.
	world.hud.stat_increase_requested.emit("DEX")
	check(world.dex_stat == base.dex + 1 and world.stat_points == 48, "a returned point is spent again")
	# Every class, from the bag; a base above the class values is all returned.
	for job: String in CLASSES.JOB_NAMES.values():
		invested(job, {"str":3, "int":2, "cha":1}, 1)
		var sum: int = total()
		var plan: Dictionary = load("res://scripts/growth/stat_reset523.gd").quote(world)
		check(plan.get("points") == 6 and plan.get("base") == initial(job) and total() == sum, "%s: 6 points and the class base" % job)
	# A character from before class creation started from 18/12/16/8/10/9: its
	# total stays too.
	invested("기사", {}, 2)
	for i: int in 6: world.set(STATS[i] + "_stat", [18,12,16,8,10,9][i])
	points = total()
	var plan_old: Dictionary = load("res://scripts/growth/stat_reset523.gd").quote(world)
	check(int(plan_old.points) + int(plan_old.base.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)) + 2 == points, "an old character keeps its total")
	invested("기사", {"str":20}, 0)
	points = total()
	world._activate_inventory_impl(reference(CANDLE), false)
	await accept()
	check(stats() == initial("기사") and world.stat_points == 20 and total() == points and held(CANDLE) == 2, "기사: straight from the bag")

## A touch on the original 스탯 초기화 button; without the original window add-on,
## the same handler.
func press_reset() -> void:
	var controller: Object = world.hud.original_main_ui_controller
	if is_instance_valid(controller) and controller.feature_window_available("stat_points"):
		if not controller.feature_window_is_open("stat_points"): world.hud.open_stat_distribution()
		for i: int in 5: await process_frame
		for node: Node in controller.feature_window("stat_points")._scene.find_children("Btn_Stat_Reset", "Node2D", true, false):
			if node.is_visible_in_tree() and node.has_meta("source_button"):
				var area: Control = node.get_meta("source_button")._input_area
				for pressed: bool in [true, false]:
					var event := InputEventScreenTouch.new()
					event.index = 6
					event.pressed = pressed
					event.position = area.get_global_transform_with_canvas() * (area.size * 0.5)
					root.push_input(event, true)
				for i: int in 3: await process_frame
				evidence["stat_window_touches"] = int(evidence.get("stat_window_touches", 0)) + 1
				return
		check(false, "the original 스탯 초기화 button is on screen")
		return
	var window: Object = load("res://scripts/ui/original_ui/source_main_stat_window.gd").new()
	window._hud = weakref(world.hud)
	window._reset()
