extends SceneTree
## World and reward rules of the original 523 data on actual Main:
##  - where a death and a return scroll lead (restart rows, HomeTerritoriesID);
##  - the two NPCs of 몽환의 섬 and 고대 정령의 무덤 enter their 특수 던전;
##  - 100 remembered places; the attendance round repeats; 혈맹 출석;
##  - an ended pass that is off sale is not listed; no reward lifts the
##    blessing above 99,999; card fusion waits for the attempt reward;
##  - two boss cards of the server's own set; level 160.
##   godot --headless --path <repo> --script res://tests/rules523_world_main_test.gd [-- --source523-pack=<root>]
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const RETURNS = preload("res://scripts/maps/current523_return_destination.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const IDLE_DROPS = preload("res://scripts/maps/idle_drop_read.gd")
const VITALS = preload("res://scripts/ui/original_ui/source_main_vitals_bindings.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const DAY := 86400
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_WORLD_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var ran: bool = PRESENCE.definitions()
	if ran:
		root.size = Vector2i(1280, 720)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world.level = 95
			destinations()
			memory_places()
			attendance()
			clan_attendance()
			ended_pass()
			blessing_limit()
			level_limit()
			boss_cards()
			fusion()
			restart_zones()
			await deaths()
			await special_npcs()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_WORLD_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "world and reward rules on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- 귀환·부활 ---------------------------------------------------------------------

func lands_at(land: int, cell: Vector2i = Vector2i.ZERO) -> Array:
	var route: Dictionary = RETURNS.for_scroll(239, land, cell)
	return [str(route.get("name", "")), int(route.get("location", {}).get("LandID", -1)), Vector2i(int(route.location.X), int(route.location.Y)) if not route.is_empty() else Vector2i.ZERO]

func destinations() -> void:
	# A world or master dungeon: the box CompetitionDungeon.HomeTerritoriesID
	# names. 47722 잊혀진 섬 골렘 연구소, 47493 라스타바드, 47313 해적섬, 49383 혼돈의
	# 개미굴, 47964 에스카로스, 47794 그림자 신전, 48482 에오딘 성채.
	for pair: Array in [[47722, 127844], [47493, 127824], [47313, 264248], [49383, 264238], [47964, 201094], [47794, 264288], [48482, 217552], [22792, 160332], [47914, 200431]]:
		var box: Dictionary = DEF.row("Territories", pair[1])
		var links: Array = DEF.related("CompetitionDungeonLand", "LandID", pair[0]).map(func(row: Dictionary) -> int: return int(DEF.row("CompetitionDungeon", int(row.CompetitionDungeonID)).HomeTerritoriesID))
		check(pair[1] in links or 160312 in links, "Land %d belongs to a dungeon with that home: %s" % [pair[0], links])
		var route: Dictionary = RETURNS.for_scroll(239, pair[0], Vector2i.ZERO)
		check(int(route.location.LandID) == int(box.LandID) and Rect2i(int(box.StartX), int(box.StartY), int(box.EndX) - int(box.StartX) + 1, int(box.EndY) - int(box.StartY) + 1).has_point(Vector2i(route.location.X, route.location.Y)), "Land %d returns to its home territory %d: %s" % [pair[0], pair[1], route.get("name")])
	check(lands_at(44544) == ["잊혀진 섬 시작 마을", 44544, Vector2i(32655, 33014)], "잊혀진 섬 restarts in its own village: %s" % [lands_at(44544)])
	check(lands_at(22801) == ["아덴 마을", 4, Vector2i(33933, 33344)], "몽환의 섬 returns to 아덴: %s" % [lands_at(22801)])
	check(lands_at(4, Vector2i(33879, 32033)) == ["설벽 야영지", 4, Vector2i(33879, 32033)], "설벽 야영지 returns to itself: %s" % [lands_at(4, Vector2i(33879, 32033))])
	check(lands_at(4, Vector2i(32357, 33757)) == ["페트라 마을", 4, Vector2i(32357, 33757)], "페트라 마을 returns to itself: %s" % [lands_at(4, Vector2i(32357, 33757))])
	check(lands_at(4, Vector2i(33623, 33242))[0] == "하이네 마을" and lands_at(4, Vector2i(34060, 32220))[0] == "오렌 마을", "elsewhere on the mainland the nearest village stays")
	for pair: Array in [[19, "요정 숲 마을"], [59, "하이네 마을"], [75, "오렌 마을"], [1, "말하는 섬 마을"], [46401, "웰던 마을"], [48401, "은기사 마을"], [53, "기란 마을"], [430, "기란 마을"], [51191, "기란 마을"]]:
		check(lands_at(pair[0])[0] == pair[1], "Land %d returns to %s: %s" % [pair[0], pair[1], lands_at(pair[0])])
	for id: int in RETURNS.REGIONAL_VILLAGES:
		check(not RETURNS.for_scroll(239, id, Vector2i.ZERO).is_empty(), "the restart row of Land %d is verified" % id)

## A death on the mainland restarts in the village of its original zone; a
## return scroll read there still leads to the nearest one.
func restart_zones() -> void:
	# cell -> [Territories row around it, village after a death, by scroll]
	for row: Array in [[Vector2i(33330, 32400), 1858, "기란 마을", "요정 숲 마을"], [Vector2i(33850, 33000), 1862, "아덴 마을", ""], [Vector2i(33060, 33080), 1856, "은기사 마을", ""],
			[Vector2i(32900, 32900), 1851, "글루딘 마을", "켄트 마을"], [Vector2i(33500, 33080), 1857, "기란 마을", "하이네 마을"], [Vector2i(33640, 32400), 1860, "웰던 마을", "웰던 마을"], [Vector2i(33850, 32100), 128101, "설벽 야영지", "설벽 야영지"]]:
		var box: Dictionary = DEF.row("Territories", row[1])
		var cell: Vector2i = row[0]
		check(cell.x >= int(box.StartX) and cell.x <= int(box.EndX) and cell.y >= int(box.StartY) and cell.y <= int(box.EndY) and str(box.Name).contains("리스타트"), "%s lies in the restart zone %s" % [cell, box.Name])
		var revived: Dictionary = RETURNS.for_scroll(0, 4, cell)
		check(str(revived.get("name", "")) == row[2] and str(revived.get("policy", "")) == RETURNS.ZONE_POLICY, "a death at %s restarts in %s: %s" % [cell, row[2], revived.get("name")])
		if not str(row[3]).is_empty(): check(lands_at(4, cell)[0] == row[3], "a scroll at %s leads to %s: %s" % [cell, row[3], lands_at(4, cell)[0]])
	for id: int in RETURNS.RESTART_ZONES:
		var box: Dictionary = DEF.row("Territories", id)
		var middle := Vector2i((int(box.StartX) + int(box.EndX)) / 2, (int(box.StartY) + int(box.EndY)) / 2)
		check(str(RETURNS.for_scroll(0, 4, middle).get("policy", "")) == RETURNS.ZONE_POLICY, "zone %d opens its village" % id)
	check(str(RETURNS.for_scroll(0, 4, Vector2i(32357, 33757)).get("name", "")) == "페트라 마을", "outside the zones the nearest village stays")

func here() -> int: return int(world._aden_play_controller().current_source_land().get("land_id", -1))

func go(land: int, box: Array) -> bool:
	var waive: Array = world.MAP523_ARRIVAL_WAIVE + world.DUNGEON523_ENTRY_WAIVE + world.CURRENT523_ADEN_PLAY.WALK_IN_WAIVE
	world.portal_cooldown = 0.0
	var moved: Dictionary = world.content523_enter_land(land, box, waive)
	await process_frame
	world.portal_cooldown = 0.0
	return check(moved.get("ok", false), "reach Land %d: %s" % [land, moved.get("reason", "")])

func deaths() -> void:
	# [Land, box to stand in, Land of the revival, name in the message].
	for row: Array in [[4, [33327, 32397, 33333, 32403], 4, "기란 마을"], [44544, [32695, 32895, 32705, 32905], 44544, "잊혀진 섬 시작 마을"], [47313, [], 47323, "해적섬 마을"], [47493, [], 43242, "침묵의 동굴"], [49383, [], 49373, "혼돈의 개미굴 야영지"], [22792, [], 46952, "오만의 탑 입구"], [19, [], 4, "요정 숲 마을"]]:
		var box: Array = row[1]
		if box.is_empty():
			var arrivals: Array = DEF.rows("Portal").map(func(portal: Dictionary) -> int: return int(portal.TargetTerritoryID)) + DEF.rows("LandTeleportTerritories").map(func(link: Dictionary) -> int: return int(link.TerritoryID))
			arrivals = arrivals.filter(func(id: int) -> bool: return int(DEF.row("Territories", id).get("LandID", -1)) == int(row[0]))
			if not check(not arrivals.is_empty(), "a way into Land %d" % row[0]): continue
			var t: Dictionary = DEF.row("Territories", int(arrivals[0]))
			box = [int(t.StartX) - 3, int(t.StartY) - 3, int(t.EndX) + 3, int(t.EndY) + 3]
		if not await go(row[0], box): continue
		world.hp = 1
		world._on_player_poison_tick(2)
		if not check(world.death_recovery.blocked(), "the character dies on Land %d" % row[0]): continue
		var revived: Dictionary = world.death_recovery.resurrect()
		await process_frame
		check(revived.get("ok", false) and here() == int(row[2]) and str(revived.message) == "%s에서 부활했습니다" % row[3], "a death on Land %d revives in %s: Land %d, %s" % [row[0], row[3], here(), revived.get("message")])
		check(world._is_walkable_world(world.player.global_position), "and on walkable ground")
		world.portal_cooldown = 0.0
		var out: Dictionary = world.return_current523_source_to_aden()
		check(out.get("ok", false) and str(out.reason) == "기란 마을로 귀환했습니다.", "the return button leads out of it: %s" % out.get("reason"))

## --- 텔레포트 NPC -------------------------------------------------------------------

func special_npcs() -> void:
	for row: Array in [[871, 51, 22801, 60], [933, 61, 430, 65]]:
		var listed: Dictionary = {}
		for npc: Dictionary in TOWN.INPUTS.project_regions(4).get(4, []):
			if int(npc.get("source523_earth_object_class_id", -1)) == row[0]: listed = npc
		if not check(not listed.is_empty(), "NPC %d stands on the mainland" % row[0]): continue
		var at: Array = listed.source_position
		if not await go(4, [int(at[0]) - 3, int(at[1]) - 3, int(at[0]) + 3, int(at[1]) + 3]): continue
		var npc: Dictionary = TOWN.record(world, str(listed.id))
		world.gold = 9999
		await world._open_town_npc_function(npc)
		check(here() == 4 and world.gold == 9999 and review() == null and str(world.hud.message_label.text).contains("아데나가 부족합니다"), "%s: one adena short asks nothing: %s" % [listed.name, world.hud.message_label.text])
		world.gold = 10007
		world.level = row[3] - 1
		await world._open_town_npc_function(npc)
		check(here() == 4 and review() == null and str(world.hud.message_label.text).contains("레벨"), "%s: below level %d is refused: %s" % [listed.name, row[3], world.hud.message_label.text])
		world.level = 95
		world.portal_cooldown = 0.0
		await world._open_town_npc_function(npc)
		if not check(review() != null and here() == 4 and world.gold == 10007, "%s: a tap asks first" % listed.name): continue
		review()._accept()
		for frame: int in 1200:
			if here() == int(row[2]) and world.dungeon_play.state.active.get("kind", "") == "special": break
			await process_frame
		check(here() == int(row[2]) and world.gold == 7, "%s takes 10,000 adena and leads to Land %d: Land %d, %d left" % [listed.name, row[2], here(), world.gold])
		var active: Dictionary = world.dungeon_play.state.active
		check(int(active.get("stage_id", 0)) == row[1] and not (active.get("groups", []) as Array).is_empty(), "with the time limit of 특수 던전 %d: %s" % [row[1], active.get("groups")])
		for frame: int in 30: await process_frame
		world.portal_cooldown = 0.0
		world.dungeon_play.stop()
		await process_frame
		check(here() == 4 and world.dungeon_play.state.active.is_empty(), "and leaving ends it")

func review() -> Control:
	var dialog: Control = world.hud.get_node_or_null("Root/TwilightConfirmation")
	return dialog if is_instance_valid(dialog) and not dialog.is_queued_for_deletion() else null

## --- 기억 장소 ----------------------------------------------------------------------

func memory_places() -> void:
	var travel: Object = world.growth.travel
	check(int(travel.POLICY.bookmark_limit) == int(DEF.row("ConstantData", 11).Value) and int(travel.POLICY.bookmark_limit) == 100, "ConstantData 11 BookmarkMaxSlotSize")
	var before: Dictionary = world.growth.state.duplicate(true)
	var mark: Dictionary = {"name":"기억", "map_id":world.active_map_id, "layout_key":travel.layout_key(), "position":[world.player.global_position.x, world.player.global_position.y]}
	var marks: Array = []
	for i: int in 16: marks.append(mark.duplicate(true))
	world.growth.state["teleport_bookmarks"] = marks
	var kept: Dictionary = travel._commit_marks(marks + [mark.duplicate(true)], int(world.growth.state.revision), "")
	check(kept.get("ok", false) and travel.marks().size() == 17, "a 17th place is remembered and saved: %s" % kept.get("message"))
	marks.clear()
	for i: int in 101: marks.append(mark.duplicate(true))
	check(travel.validate(marks.slice(0, 100)).is_empty() and not travel.validate(marks).is_empty(), "100 places are valid, 101 are not")
	world.growth.state = before

## --- 출석 -------------------------------------------------------------------------

func attendance() -> void:
	var service: Object = world.unconfirmed523
	var events: Dictionary = service.state.domains.events
	var saved: Dictionary = events.duplicate(true)
	var clock: int = service.effective_now()
	var key: String = "8:39:KR"
	# A save of the earlier build whose 35 days are all received.
	var claims: Dictionary = {}
	for index: int in range(1, 36): claims[str(index)] = true
	events.attendance = {key:{"count":35, "last_day":service.domains.events._local_day(service._fresh_context(service.state)), "claims":claims},
		"18:39:KR":{"count":0, "last_day":-1, "claims":{"1":true, "2":true, "3":true, "4":true}}}
	check(open_days(service) == [], "nothing more on the day of the 35th reward")
	service.test_now = clock + DAY
	check(open_days(service) == [[1, 1]], "the next day opens day 1 of a new round: %s" % [open_days(service)])
	var claimed: Dictionary = service.execute("events", {"action":"attendance_claim", "version_id":8, "index":1}, int(service.state.revision), service.fingerprint())
	var progress: Dictionary = service.state.domains.events.attendance[key]
	check(claimed.get("ok", false) and int(progress.count) == 1 and int(progress.get("round", 0)) == 1 and progress.claims == {"1":true}, "day 1 pays once: %s %s" % [claimed.get("error", ""), progress])
	check(open_days(service) == [], "one reward a day")
	for day: int in range(2, 8):
		service.test_now = clock + day * DAY
		service.execute("events", {"action":"attendance_claim", "version_id":8, "index":day}, int(service.state.revision), service.fingerprint())
	check(int(service.state.domains.events.attendance[key].count) == 7 and open_days(service) == [[2, 1]], "seven days open the first 누적 reward again: %s" % [open_days(service)])
	check(world._save_game(true) == OK, "the round is saved")
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path())).unconfirmed523.domains.events
	check(int(written.attendance[key].get("round", 0)) == 1 and service.domains.events.validate_state(written).is_empty(), "and valid when read back")
	service.test_now = -1
	service.state.domains.events = saved
	service.state.domains.jade_grail.latest_at = 0

func open_days(service: Object) -> Array:
	return service.attendance_rows().get("rows", []).filter(func(row: Dictionary) -> bool: return str(row.reason).is_empty()).map(func(row: Dictionary) -> Array: return [int(row.type_id), int(row.index)])

func clan_attendance() -> void:
	var clan: Object = world.clan523
	world.gold = 1000000
	if not clan.has_clan(): check(clan.create(world, "출석 시험").get("ok", false), "a clan")
	clan.now_override = int(Time.get_unix_time_from_system())
	check(not clan.state.has("attended_day"), "a clan of an earlier save has no attendance yet")
	var coin: int = int(world.inventory.get("명예 코인", 0))
	var done: Dictionary = clan.attend(world)
	check((done.get("granted", []) as Array).any(func(text: String) -> bool: return text == "기사단의 증표 20"), "and 기사단의 증표 20: %s" % [done.get("withheld")])
	check(done.get("ok", false) and int(world.inventory.get("명예 코인", 0)) == coin + 100, "혈맹 출석 pays AttendanceVersion 58's 명예 코인 100: %s" % done.get("reason"))
	check(str(done.get("reason", "")).begins_with("혈맹 출석을 완료했습니다."), "with the original message")
	check(not clan.attend(world).get("ok", true) and int(world.inventory.get("명예 코인", 0)) == coin + 100, "once a day")
	var saved: Dictionary = clan.export_state()
	clan.import_state(saved)
	check(clan.problem.is_empty() and clan.attended_today(), "the day is kept by a save")
	clan.now_override += DAY
	check(clan.attend(world).get("ok", false) and int(world.inventory.get("명예 코인", 0)) == coin + 200, "and again the next day")
	member_steps(clan)
	clan.now_override = -1
	var controller: Object = world.hud.original_main_ui_controller
	if controller == null: return
	clan.state.erase("attended_day")
	world.hud.open_clan523()
	check(controller.clan_window_is_open() and clan.attended_today() and int(world.inventory.get("명예 코인", 0)) == coin + 300, "opening the 혈맹 window attends, as in the original")
	check((controller._clan_window.node_keys() as Dictionary).keys().any(func(key: String) -> bool: return key.ends_with("Nd_Attendance")), "and shows 출석 현황")
	world.hud.open_clan523()
	check(int(world.inventory.get("명예 코인", 0)) == coin + 300, "opening it again pays nothing")
	controller.close_clan_window()
	world.hud.call("_close_workspace")

## AttendanceVersion 28: the highest step yesterday's attending members reach.
func member_steps(clan: Object) -> void:
	var steps: Array = clan.definition().attendance_steps
	check(steps.map(func(step: Dictionary) -> Array: return [int(step.goal), int(step.class_id), int(step.amount)]) == [[5, 3631, 5], [10, 3631, 10], [20, 3631, 20], [30, 3631, 30], [40, 3631, 40], [50, 3631, 50]], "the six original steps: %s" % [steps])
	check([0, 4, 5, 9, 10, 49, 50, 80].map(func(count: int) -> int: return int(clan.attendance_step(steps, count).get("goal", 0))) == [0, 0, 5, 5, 10, 40, 50, 50], "one step, the highest")
	var roster: Dictionary = world.ai_users.state.state.roster
	var kept_roster: Dictionary = roster.duplicate(true)
	var kept: Dictionary = clan.state.duplicate(true)
	var coin: int = int(world.inventory.get("명예 코인", 0))
	var today: int = clan.day_key(clan.now())
	# [AI members, days since they joined, the player attended yesterday, paid step, counted]
	for row: Array in [[4, 2, true, 5, 5], [4, 2, false, 0, 4], [9, 1, true, 10, 10], [9, 0, true, 0, 1], [49, 3, true, 50, 50]]:
		for id: String in roster.keys():
			if str(roster[id].get("clan", "")) == "player_clan": roster.erase(id)
		for index: int in int(row[0]):
			roster["step%d" % index] = {"name":"출석%d" % index, "class":"knight", "level":50, "clan":"player_clan", "rank":3, "joined_at":clan.now() - int(row[1]) * DAY}
		clan.state.attended_day = today - (1 if row[2] else 2)
		clan.state.erase("attended_yesterday")
		world.inventory["명예 코인"] = coin
		check(clan.yesterday_count(world) == row[4], "%s: yesterday %d" % [row, clan.yesterday_count(world)])
		var done: Dictionary = clan.attend(world)
		var got: int = int(world.inventory.get("명예 코인", 0)) - coin
		check(done.get("ok", false) and got == 100 + int(row[3]), "%s pays 100 + %d: %d %s" % [row, row[3], got, done.get("reason")])
		check(clan.yesterday_count(world) == row[4] and clan.attending_count(world, today) == int(row[0]) + 1 and clan.attending_count(world, today) == world.ai_users.society().member_count(), "the counts stay after attending and never pass the real members")
		check(not clan.attend(world).get("ok", true) and int(world.inventory.get("명예 코인", 0)) == coin + got, "the step too is paid once a day")
	check((clan.definition().attendance as Array).size() == 2, "the cached rewards of the day are unchanged")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(clan.export_state()))
	clan.import_state(saved)
	check(clan.problem.is_empty() and int(clan.state.attended_yesterday) == 50, "the count is kept by a save")
	saved.erase("attended_yesterday")
	clan.import_state(saved)
	check(clan.problem.is_empty() and clan.yesterday_count(world) == 49, "a save of the earlier build opens")
	saved.attended_yesterday = -1
	check(not preload("res://scripts/clan523/clan523.gd").validate(saved).is_empty(), "a negative count is refused")
	roster.clear(); roster.merge(kept_roster)
	clan.import_state(kept)
	world.inventory["명예 코인"] = coin

func ended_pass() -> void:
	var service: Object = world.unconfirmed523
	var pass_row: Dictionary = DEF.row("PassSystem", 692)
	check(not bool(DEF.row("MarketPurchase_Korean", int(pass_row.MarketPurchaseID)).OnSale) and bool(DEF.row("MarketPurchase_Korean", int(DEF.row("PassSystem", 724).MarketPurchaseID)).OnSale), "692 is off sale, 724 is on sale")
	var end: int = service.domains.events._timestamp(int(pass_row.SeasonEndDateTimeID), service.context())
	service.state.domains.jade_grail.latest_at = 0
	service.test_now = end + 10 * DAY
	var shown: Array = service.pass_rows(false).get("passes", []).map(func(row: Dictionary) -> int: return int(row.id))
	check(not 692 in shown and 724 in shown, "an ended pass that is off sale is not listed as running: %s" % [shown])
	service.test_now = end - 10 * DAY
	service.state.domains.jade_grail.latest_at = 0
	service.state.domains.events.latest_at = 0
	shown = service.pass_rows(false).get("passes", []).map(func(row: Dictionary) -> int: return int(row.id))
	check(692 in shown, "in its own season it is: %s" % [shown])
	service.test_now = -1
	service.state.domains.jade_grail.latest_at = 0

## --- 축복·레벨 상한 -----------------------------------------------------------------

func blessing_limit() -> void:
	var service: Object = world.ain_service
	check(service.charge_cap() == 99999, "EinasadLevel2 599,994,000 / EinasadVariable 42")
	var routines: Object = world.routines
	var paid: int = 0
	for id: int in routines.contract().get("missions", {}):
		var mission: Dictionary = routines.mission(id)
		if not (mission.reasons as Array).is_empty() or not mission.rewards.any(func(reward: Dictionary) -> bool: return reward.kind == "blessing") or int(mission.type) == routines.SRC.COMPLETE_TYPE: continue
		routines.advance()
		routines.state.progress[str(id)] = int(mission.goal.amount)
		service.blessing = 99900 if paid == 0 else 250000
		var claimed: Dictionary = routines.claim(id)
		check(claimed.get("ok", false) and service.blessing == (99999 if paid == 0 else 250000), "mission %d stops at the limit and keeps an older higher balance: %s %d" % [id, claimed.get("error", ""), service.blessing])
		paid += 1
		if paid == 2: break
	check(paid == 2, "two missions that pay the blessing")
	service.blessing = 0

func level_limit() -> void:
	var rows: Array = DEF.rows("Experience")
	check(rows.size() == 160 and rows.all(func(row: Dictionary) -> bool: return int(row.Level) <= 160), "Experience ends at level 160")
	var before: Array = [world.level, world.experience, world.exp_need, world.max_hp, world.max_mp, world.attack_power, world.defense, world.stat_points]
	world.level = 159; world.exp_need = 100; world.experience = 1000000000000000
	world._check_level_up(true)
	check(world.level == 160, "level 159 rises to 160 and no further: %d" % world.level)
	check(not world.death_recovery._exp_gain(1000).has("level"), "a recovered loss gives no level above 160")
	check(int(world.monsterbook523_runtime.economy.experience_state(1000).level) == 160, "nor does a monster book reward")
	# The bar stays full at the limit while experience goes on.
	var controller: Object = world.hud.original_main_ui_controller
	if controller != null and controller.get("_pack") != null:
		var bar: Dictionary = VITALS.build_exp(controller._pack, 500, 100)
		check(bar.get("ok", false) and float(bar.get("percent", 0.0)) == 100.0, "the experience bar is full, not above 100%%: %s" % bar.get("percent"))
	world.level = before[0]; world.experience = before[1]; world.exp_need = before[2]; world.max_hp = before[3]; world.max_mp = before[4]
	world.attack_power = before[5]; world.defense = before[6]; world.stat_points = before[7]

## --- 보스 카드 ----------------------------------------------------------------------

func boss_cards() -> void:
	for pair: Array in [[64852, 160062], [64862, 160062], [100942, 353254]]:
		check(DEF.related("NpcItemDropView", "NpcClassID", pair[0]).any(func(row: Dictionary) -> bool: return int(row.ItemClassID) == pair[1]), "NpcClass %d drops ItemClass %d" % pair)
		var npc: Dictionary = DEF.row("NpcClass", pair[0])
		var identity: Dictionary = {"kind":DROPS.KIND, "source_npc_id":pair[0], "source_sprite_id":npc.Sprite, "source_desc_id":npc.DescId, "source_name":npc.Name,
			"source_input_identity":DEF.identity(), "current_source_admitted":true, "source_clock_offset_minutes":540}
		if not check(DROPS.native(identity), "a native drop identity"): continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		# The idle warm-up of the map reads the boss first; the kill reuses it.
		DROPS._current_documents.clear(); DROPS._definition_lru.clear(); DROPS._roll_memo.clear()
		var warmed: Dictionary = IDLE_DROPS.finish({"identity":identity}, world.loot_catalog, 540)
		check(warmed.has(str(pair[1])), "%s: the idle warm-up already lists the card" % npc.Name)
		LOOT.roll_detailed([], true, world.loot_catalog, rng, "", identity)
		var groups: Dictionary = DROPS.candidates_for_roll(identity, world.loot_catalog, true)
		check(groups.has(str(pair[1])), "%s can drop %s: %s" % [npc.Name, DEF.row("ItemClass", pair[1]).Name, DROPS.diagnostics.get("source_condition_evidence", {}).get(str(pair[1]), {}).get("reason", "")])
		evidence["card %d" % pair[0]] = [groups.get(str(pair[1]), {}).get("kind", ""), str(groups.get(str(pair[1]), {}).get("item", {}).get("grade", ""))]

## --- 합성 시도 보상 -------------------------------------------------------------------

func fusion() -> void:
	var cards: Object = world.card_draw_fusion
	var before: Dictionary = cards.export_state()
	var pool: Array = cards.pools["변신"]["희귀"]
	var identity: String = str(pool[0].id)
	cards.owned["변신"][identity] = true
	cards.spare["변신"][identity] = 400
	cards.pity["변신"]["희귀"] = 13
	cards.credit_original_points("변신", "희귀")
	if not check(world.SOURCE_FUSION_POINTS.reward(world, "변신", "희귀").get("ok", false), "the original attempt reward can be paid"): return
	var passed: bool = true
	for i: int in 40:
		if cards.can_claim_original_points("변신", "희귀"): break
		close_reveal()
		world._on_card_fusion_requested("변신", "희귀", 10)
		passed = passed and int(cards.pity["변신"]["희귀"]) <= 20
	check(int(cards.pity["변신"]["희귀"]) == 20 and passed, "a batch stops at the goal count 20: %d" % int(cards.pity["변신"]["희귀"]))
	close_reveal()
	var spare: int = int(cards.spare["변신"][identity])
	world._on_card_fusion_requested("변신", "희귀", 1)
	check(int(cards.spare["변신"][identity]) == spare and world.hud.message_label.text == DEF.row("UITextData_Korean", 53974).Description, "no fusion before the reward is received: %s" % world.hud.message_label.text)
	check(world.claim_source_fusion_reward("변신", "희귀").get("ok", false) and int(cards.pity["변신"]["희귀"]) == 0, "the reward empties the count")
	close_reveal()
	world._on_card_fusion_requested("변신", "희귀", 1)
	check(int(cards.spare["변신"].get(identity, 0)) < spare, "and fusion goes on")
	close_reveal()
	cards.import_state(before)

func close_reveal() -> void:
	var stage: Variant = world.hud.get("card_reveal_stage")
	if is_instance_valid(stage): stage.free()
	world.hud.set_fusion_result_covered(false)
