extends SceneTree
## 자동 사냥 스케줄 on actual Main with the original pack, driven through the
## original 스케줄 window:
## - 스케줄 시작 runs the saved options and daily limits (not only the teleport
##   and AUTO), 스케줄 중지 ends them and ordinary AUTO stays ordinary;
## - ConstantData 52444 ScheduleLevelLimit is the level limit;
## - the active list goes on by priority when a category's daily time is used up;
## - AutoScheduleReportType 142: no HP potion stops the schedule with its
##   original text, after 자동 구매 and 자동 귀환 had their turn.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELD: int = 104 # [필드] 용의 계곡 삼거리, 11,000 아데나
const LACK_POTION: int = 142
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node
var hud: Node
var m: Object
var window: Object
var potion: String = ""
var return_scroll: String = ""
var steps: Array[String] = []
var texts: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_AUTO_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int = 6) -> void:
	for i: int in count: await process_frame

func run() -> void:
	var ran: bool = false
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world._clear_monsters()
			hud = world.hud
			m = world.inventory_automation.maintenance
			ran = await main()
		world.queue_free()
		await frames(4)
	print("RULES523_AUTO_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "the 자동 사냥 스케줄 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func open() -> bool:
	hud.open_schedule()
	await frames()
	window = hud.original_main_ui_controller.feature_window("schedule") if hud.original_main_ui_controller != null else null
	return window != null and window.is_open()

func original(table: String, id: int, column: String = "Description") -> String:
	return plain(str(SOURCE.row(table, id).get(column, "")).strip_edges())

func plain(text: String) -> String: return " ".join(text.replace("\r", "").split("\n", false))

func report(id: int) -> String:
	return original("DescData_Korean", int(SOURCE.row("AutoScheduleReportType", id).MessageDescID))

func confirm(accept: bool = true) -> String:
	var dialog: Node = hud.get_node_or_null("Root/TwilightConfirmation")
	if dialog == null: return ""
	var body: String = " ".join(dialog._pages)
	for page: int in dialog._pages.size():
		if is_instance_valid(dialog) and not dialog.is_queued_for_deletion(): dialog.call("_accept" if accept else "_cancel")
	return body

## 스케줄 시작 at `ground` (-1: nothing tapped); the review's text.
func start(ground: int = FIELD) -> String:
	texts.clear()
	steps.clear()
	window.selected = ground
	window.refresh()
	var asked: Variant = window._start()
	var body: String = confirm()
	await frames(2)
	print("RULES523_AUTO_START ", JSON.stringify({"asked":asked, "auto":world.player.auto_enabled, "message":hud.message_label.text, "gold":world.gold, "at":here(), "open":window.is_open(), "status":m.schedule_machine.status}))
	return body

func schedule() -> Dictionary: return m.schedule_settings()

## One hunting check, without its half-second wait.
func hunt() -> bool:
	m.next_automatic_check_ms = 0
	world.portal_cooldown = 0.0
	return m.try_automatic()

func town(limit: int = 6) -> void:
	for i: int in limit:
		if str(schedule().phase) == "idle": return
		world.portal_cooldown = 0.0
		m.next_schedule_step_ms = 0
		m._schedule_tick()

func here() -> Array: return world.orim_current_land().get("cell", [])

func give(key: String, amount: int) -> void:
	for uid: String in world.item_instances.keys():
		if str(world.item_instances[uid].get("name", "")) == key: world.item_instances.erase(uid)
	if amount > 0: world.inventory[key] = amount
	else: world.inventory.erase(key)
	world.mark_ownership_changed()

func no_potions() -> void:
	for row: Dictionary in world.hud_potion_candidates(): give(str(row.name), 0)

func stop() -> void:
	window._stop()
	if world.player.auto_enabled: world.player.set_auto_enabled(false)

func main() -> bool:
	if not check(await open(), "the original 스케줄 window opens"): return false
	m.schedule_step_listener = func(name: String, detail: Dictionary) -> void:
		steps.append(name)
		texts.append(str(detail.get("text", "")))
		print("RULES523_AUTO_STEP ", JSON.stringify({"step":name, "detail":detail, "at":here()}))
	world.gold = 9000000
	var options: Dictionary = world.auto_hunting_local_settings()
	if window.has_method("_start_ground"):
		# A character that never confirmed the local movement yet.
		check(not options.enabled, "the local movement starts off")
		var listed: Dictionary = schedule()
		listed["presets"] = {"active":1, "lists":[[594, FIELD], [], []]}
		check(m.schedule_save(listed), "a list with a closed ground first")
		window.refresh()
		check(window._start_ground() == FIELD, "the first ground it can start at: %d" % window._start_ground())
		check(str(window._spec().get("Nd_Time/Label_Time_Num", {}).get("text", "")) == "0 / 5 시간", "the daily hours show before the start")
	options.merge({"enabled":true, "gem_wallet_enabled":true}, true)
	check(world.auto_hunting_set_local_settings(options).ok, "the 지역 이동 opt-in")
	potion = world.hud_potion_name()
	return_scroll = m.schedule_scroll_key(int(m.schedule_definitions().scroll_id))
	if not check(not potion.is_empty(), "the starter kit holds an HP potion"): return false
	if level_limit() and await options_run():
		await list_goes_on()
		await potions()
		await saves()
	return true

func level_limit() -> bool:
	var limit: int = int(SOURCE.row("ConstantData", 52444).Value)
	check(str(SOURCE.row("ConstantData", 52444).Name) == "ScheduleLevelLimit" and limit == 15, "ConstantData 52444 ScheduleLevelLimit")
	var level: int = world.level
	for pair: Array in [[limit - 1, false], [limit, true], [54, true]]:
		world.level = pair[0]
		check(m.schedule_availability().ok == pair[1], "level %d: schedule %s" % pair)
	world.level = limit - 1
	if m.has_method("schedule_begin"):
		var refused: Dictionary = m.schedule_begin(11)
		check(not refused.ok and refused.reason == original("UITextData_Korean", 45104) and not m.schedule_enabled(), "below it 스케줄 시작 says the original text")
	world.level = maxi(level, 99)
	world.hp = world._effective_max_hp()
	return true

func options_run() -> bool:
	check(m.schedule_set_options({"save_life_percent":50}).ok, "자동 귀환 50%")
	var scroll: String = m.schedule_scroll_key(int(m.schedule_definitions().scroll_id))
	if not check(not scroll.is_empty(), "귀환 주문서 held"): return false
	var gold: int = world.gold
	var scrolls: int = world.inventory[scroll]
	check(not m.schedule_enabled(), "the route is off before the start")
	await start()
	if not check(world.player.auto_enabled and gold - world.gold == 11000 and m.schedule_edit_locked(), "스케줄 시작: 11,000 아데나, AUTO on (%s)" % hud.message_label.text): return false
	if not check(m.schedule_enabled() and int(schedule().hunt_category) == 11, "스케줄 시작 turns the schedule route on in 아덴 필드"): return false
	var field: Array = here()
	check(not hunt(), "full HP: hunting goes on")
	world.hp = maxi(1, world._effective_max_hp() / 20)
	check(hunt() and here() != field and world.inventory.get(scroll, 0) == scrolls - 1, "HP 5%%: 자동 귀환 with one scroll")
	town(3)
	check(str(schedule().phase) == "stocked" and not world.player.auto_enabled, "HP is waited for in town")
	world.hp = world._effective_max_hp()
	town()
	check(world.player.auto_enabled and absi(here()[0] - field[0]) <= 3 and absi(here()[1] - field[1]) <= 3, "back at the hunting ground")
	check(m.schedule_edit_locked(), "and the schedule is still running")
	stop()
	check(not world.player.auto_enabled and not m.schedule_enabled() and int(schedule().hunt_category) == 0 and int(schedule().save_life_percent) == 50, "스케줄 중지 ends the route and keeps the options")
	world.player.set_auto_enabled(true)
	world.hp = maxi(1, world._effective_max_hp() / 20)
	check(not hunt() and world.player.auto_enabled, "ordinary AUTO never returns by the schedule")
	world.player.set_auto_enabled(false)
	# 45074: HP already at or below the set percent.
	window._select_saved(FIELD)
	window._start()
	check(confirm().is_empty() and not world.player.auto_enabled and hud.message_label.text == original("UITextData_Korean", 45074), "too little HP for 자동 귀환: refused with the original text")
	world.hp = world._effective_max_hp()
	check(m.schedule_set_options({"save_life_percent":0}).ok, "자동 귀환 off")
	# CancelByOverWeight (191): refused before the paid teleport.
	give(potion, 10000000)
	world._refresh_inventory_hud()
	var before: int = world.gold
	check(m.schedule_overweight() and (await start()).is_empty() and world.gold == before and not world.player.auto_enabled and shown(191), "over the carrying capacity: refused at no cost (%s)" % hud.message_label.text)
	give(potion, 5)
	world._refresh_inventory_hud()
	return true

## Home, healed, no daily time used, `potions` HP potions held, `options` set.
func ready(options: Dictionary, held: int = 5) -> void:
	stop()
	world.portal_cooldown = 0.0
	world.return_current523_source_to_aden()
	world.portal_cooldown = 0.0
	world.hp = world._effective_max_hp()
	world.gold = 9000000
	no_potions()
	if held > 0: give(potion, held)
	give(return_scroll, 9)
	var next: Dictionary = schedule()
	next.merge({"time_used":{}, "save_life_percent":0, "buy":false, "buy_first":false, "buy_list":[]}, true)
	next.merge(options, true)
	check(m.schedule_save(next), "options saved")

func spend_time(category: int) -> void:
	m._schedule_in_memory(SCHEDULE.add_time(schedule(), category, m.schedule_day(), SCHEDULE.category_limit(m.schedule_definitions(), category)))

func shown(id: int) -> bool: return hud.message_label.text.begins_with(report(id))

func list_goes_on() -> void:
	# 594 is a 특수 던전 whose hours are spent; 484 costs 10 다이아.
	ready({"presets":{"active":1, "lists":[[FIELD, 594, 484], [], []]}})
	world.inventory["다이아"] = 25
	var play: RefCounted = world.dungeon_play
	for group: Dictionary in play.special_entry(41).destinations[0].place.time_groups:
		var spent: Dictionary = play.pool(int(group.row.ID), int(Time.get_unix_time_from_system()))
		spent.merge({"base":0, "bonus":0}, true)
		play.state.pools[str(int(group.row.ID))] = spent
	if not check(window._assess(window._entry(484)).ok and not window._assess(window._entry(594)).ok, "하딘 ground open, 특수 던전 closed: %s" % window._assess(window._entry(484)).get("reason", "")): return
	var body: String = await start(-1)
	check(world.player.auto_enabled and int(schedule().hunt_category) == 11, "without a tapped ground 스케줄 시작 takes 1순위")
	check("다이아가 소모될 수" in body and "아데나가 자동으로 사용" in body, "the review tells what the rest of the list costs: " + body)
	if not check(m.schedule_enabled(), "the schedule runs"): return
	var field: Array = here()
	var gold: int = world.gold
	spend_time(11)
	check(hunt(), "아덴 필드 time used up: 시간종료로 귀환")
	town()
	check(world.player.auto_enabled and int(schedule().hunt_category) == 21 and here() != field and world.inventory["다이아"] == 15 and world.gold == gold, "the closed ground is left out, the next one is entered for 10 다이아 (%s)" % hud.message_label.text)
	check(m.schedule_edit_locked() and "next_ground" in steps, "and AUTO hunts there")
	spend_time(21)
	check(hunt(), "하딘 time used up too")
	town()
	check(not world.player.auto_enabled and not m.schedule_enabled() and hud.message_label.text == original("DescData_Korean", int(SOURCE.row("AutoScheduleReportType", 12).MessageDescID)), "nothing left: 모든 스케줄이 완료 (%s)" % hud.message_label.text)
	world.gold = gold
	check((await start(-1)).is_empty() and world.gold == gold and not world.player.auto_enabled and hud.message_label.text == "이용 시간 만료", "no start and no cost while the day's time is used up")
	ready({})
	world.inventory["다이아"] = 3
	await start(-1)
	spend_time(11)
	hunt()
	town()
	check(not world.player.auto_enabled and not m.schedule_enabled() and shown(122) and world.inventory["다이아"] == 3, "too few 다이아 for the next ground: 비용 부족 (%s)" % hud.message_label.text)
	# A full bag that empties nothing stops in town instead of returning again.
	ready({"presets":{"active":1, "lists":[[], [], []]}})
	await start()
	var definitions: Dictionary = m.schedule_definitions().duplicate(true)
	definitions.slot_capacity = 1
	m.schedule_definitions_override = definitions
	check(hunt(), "인벤토리가 가득 차 귀환")
	town()
	m.schedule_definitions_override = null
	check(not world.player.auto_enabled and shown(324), "still full in town: 소지품이 가득 차 (%s)" % hud.message_label.text)

func potions() -> void:
	var lack: String = report(LACK_POTION)
	check(lack.begins_with("체력 회복제 부족"), "AutoScheduleReportType 142: " + lack)
	# Neither 자동 구매 nor 자동 귀환: stops where it is and says why.
	ready({})
	await start()
	var field: Array = here()
	check(not hunt() and world.player.auto_enabled, "potions held: hunting goes on")
	no_potions()
	check(hunt() and not world.player.auto_enabled and not m.schedule_enabled() and here() == field and hud.message_label.text == lack, "no potion left: the schedule stops with the original text (%s)" % hud.message_label.text)
	# 자동 귀환 comes first, at its own HP, and the town visit brings no potion.
	ready({"save_life_percent":50})
	await start()
	no_potions()
	check(not hunt() and world.player.auto_enabled, "자동 귀환 on: hunting goes on above the set HP")
	world.hp = world._effective_max_hp() / 3
	check(hunt() and here() != field and steps[-1] == "return", "at the set HP it returns first")
	town(3)
	check(not world.player.auto_enabled and not m.schedule_enabled() and hud.message_label.text == lack and here() != field, "then stops in town with the original text (%s)" % hud.message_label.text)
	# 자동 귀환 without a return item cannot take its turn.
	ready({"save_life_percent":50})
	await start()
	no_potions()
	give(return_scroll, 0)
	check(hunt() and not world.player.auto_enabled and here() == field and hud.message_label.text == lack, "no 귀환 주문서: stops at once (%s)" % hud.message_label.text)
	# 자동 구매 comes first: town, purchase, back to the ground.
	ready({}, 0)
	var goods: Array = m.schedule_buy_candidates().filter(func(entry: Dictionary) -> bool: return int(entry.item_class_id) == 237)
	if not check(not goods.is_empty() and m.schedule_register_buy(237, 2, goods[0]).ok, "잡화상 potion 237 registered"): return
	var entries: Array = schedule().buy_list
	ready({"buy":true, "buy_list":entries})
	give(str(goods[0].key), 1)
	await start()
	no_potions()
	check(hunt() and steps[-1] == "return", "자동 구매 on: returns to buy")
	town()
	check(world.player.auto_enabled and m.schedule_owned(str(goods[0].key)) == 2 and absi(here()[0] - field[0]) <= 3, "bought two and hunts on (%s)" % hud.message_label.text)
	no_potions()
	world.gold = 0
	hunt()
	town()
	check(not world.player.auto_enabled and not m.schedule_enabled() and shown(LACK_POTION), "the purchase fails: stops with the original text (%s)" % hud.message_label.text)
	# 소모품 구매 먼저: bought before the teleport.
	ready({"buy":true, "buy_first":true, "buy_list":entries}, 0)
	await start()
	check(steps.has("buy_first") and world.player.auto_enabled and m.schedule_owned(str(goods[0].key)) == 2, "부족한 소모품 구매 먼저 시작")
	# 43941: started without any after the original question.
	ready({}, 0)
	var body: String = await start()
	check(original("UITextData_Korean", 43941).split(".")[0] in body, "the start asks first: " + body)
	check(world.player.auto_enabled and not hunt() and world.player.auto_enabled, "confirmed: hunts without a potion")
	give(potion, 1)
	hunt()
	no_potions()
	check(hunt() and hud.message_label.text == lack, "one found and used up: stops")
	# Without 자동 HP 회복 the schedule does not depend on potions.
	ready({})
	await start()
	no_potions()
	world.set_consumable_auto_settings({"hp_enabled":false})
	check(not hunt() and world.player.auto_enabled, "자동 HP 회복 off: no stop")
	world.set_consumable_auto_settings({})

func saves() -> void:
	# 스케줄 중지 while it waits in town.
	ready({"save_life_percent":50})
	await start()
	world.hp = world._effective_max_hp() / 3
	hunt()
	town(3)
	window.refresh()
	window._stop()
	check(str(schedule().phase) == "idle" and not m.schedule_enabled() and not m.schedule_edit_locked(), "스케줄 중지 in town ends it")
	# The settings screen's own route outlives a window schedule.
	ready({})
	check(m.enable_schedule(true, true).ok, "settings screen route on")
	await start()
	stop()
	check(m.schedule_enabled(), "스케줄 중지 keeps the settings screen's route")
	# AUTO switched on by hand without a potion hunts on until one was used up.
	no_potions()
	world.player.set_auto_enabled(true)
	check(not hunt() and world.player.auto_enabled, "the settings screen's route: AUTO without a potion is the player's choice")
	give(potion, 1)
	hunt()
	no_potions()
	check(hunt() and not world.player.auto_enabled and shown(LACK_POTION) and m.schedule_enabled(), "and stops with the original text once one is used up (%s)" % hud.message_label.text)
	give(potion, 5)
	# An old save has no started_here and may hold that route.
	var old: Dictionary = JSON.parse_string(JSON.stringify(world.inventory_automation.state))
	old.maintenance.schedule.erase("started_here")
	check(world.inventory_automation.valid(old), "an old schedule save is valid")
	world.inventory_automation.restore(old)
	check(m.schedule_enabled() and m.reconnect_wait and not schedule().get("started_here", true), "and loads as it was")
	check(m.disable_schedule().ok, "settings screen route off")
	ready({})
	await start()
	check(world._save_game(true) == OK, "saved while the schedule runs")
	world._load_game(true)
	await frames(2)
	check(not world.source_save_blocked and not m.schedule_enabled() and not m.schedule_edit_locked() and int(schedule().hunt_category) == 0, "접속 종료: the schedule does not outlive its session")
