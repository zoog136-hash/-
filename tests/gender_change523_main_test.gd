extends SceneTree
## 상점 product 클래스 성별 변경 (gender_change523.gd) on actual Main with two
## characters of one account, by touch in the original window: only the other
## sex can be bought, 다이아 / month count / points / sex are one save, a
## refused save keeps all of them, and the character comes back changed while
## the other character stays as it was. Needs an empty profile.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const CHANGE = preload("res://scripts/characters/gender_change523.gd")
const DIAMOND := "다이아"
const MYTH := "m508:1:11152"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node
var store: RefCounted

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GENDER_CHANGE_FAIL ", label)
	return ok

func frames(count: int) -> void:
	for _i: int in count: await process_frame

func run() -> void:
	_rules()
	if PRESENCE.definitions():
		if OS.get_environment("TWILIGHT_CHARACTER_REGRESSION_ISOLATED") != "1" or FileAccess.file_exists(ACCOUNT.DEFAULT_PATH):
			printerr("GENDER_CHANGE_FAIL a fresh isolated profile is required")
			quit(2)
			return
		root.size = Vector2i(2000, 897)
		ACCOUNT.session.clear()
		await _characters()
		ACCOUNT.session.clear()
	print("GENDER_CHANGE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, PRESENCE.definitions(), "the purchase in the original window on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The one-save permission, without any pack.
func _rules() -> void:
	check(not CHANGE.stores("a", 1, 2) and CHANGE.stored_gender(1) == 1, "no save stores another sex by itself")
	check(not CHANGE.begin("a", 1, 1) and not CHANGE.begin("a", 0, 1) and not CHANGE.begin("", 1, 2) and not CHANGE.begin("a", 1, 3), "only one sex to the other of a known character")
	check(CHANGE.begin("a", 1, 2) and not CHANGE.begin("b", 2, 1), "one change at a time")
	check(CHANGE.stores("a", 1, 2) and CHANGE.stores("a", 1, 2.0) and not CHANGE.stores("b", 1, 2) and not CHANGE.stores("a", 2, 2) and not CHANGE.stores("a", 1, 1) and not CHANGE.stores("a", 1, null), "it stores that character's new sex only")
	CHANGE.end()
	check(not CHANGE.stores("a", 1, 2) and CHANGE.stored_gender(1) == 1, "and ends with the save")
	check(CHANGE.is_service(85582, {"UnitID":281,"ClassID":82,"Amount":1}) and not CHANGE.is_service(95441, {"UnitID":281,"ClassID":82,"Amount":1}) and not CHANGE.is_service(85582, {"UnitID":281,"ClassID":101,"Amount":1}), "no other service offer is let through")

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--shots="): continue
		await frames(40)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))

func _enter(id: String) -> bool:
	if not check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the lobby selects the character"): return false
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	return check(ACCOUNT.session.id == id, "Main plays it")

func _leave() -> void:
	check(world._save_game(true) == OK, "saved on leaving")
	while world.background_save_pending(): await process_frame
	world.queue_free()
	await frames(4)

func _records() -> Dictionary:
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.path))
	ACCOUNT.expand(payload)
	var out: Dictionary = {}
	for entry: Dictionary in payload[ACCOUNT.KEY].characters: out[entry.id] = [int(entry.gender_id), int(entry.state.source_visual_context.gender_id)]
	return out

func buttons(node: Node, method: String, arguments: Array, out: Array) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (arguments.is_empty() or source._activation.get_bound_arguments() == arguments) and source._input_available():
			out.append(source._input_area.get_global_transform_with_canvas() * (source._input_area.size * 0.5))
	for child: Node in node.get_children(): buttons(child, method, arguments, out)
	return out

func press(method: String, arguments: Array = []) -> bool:
	var found: Array = buttons(world.hud, method, arguments, [])
	if not check(not found.is_empty(), "%s %s takes a touch (%s)" % [method, arguments, world.hud.message_label.text]): return false
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = found[-1]
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(6)
	return true

func window() -> RefCounted:
	return world.hud.original_main_ui_controller.feature_window("gender_change")

func dialog() -> Node:
	return world.hud.get_node_or_null("Root/TwilightConfirmation")

func _open_from_shop() -> bool:
	world.hud.open_shop()
	await frames(8)
	var shop: RefCounted = world.hud.original_main_ui_controller._shop_window
	var tab: int = -1
	for index: int in shop.tabs.size():
		if shop.tabs[index].products.has(CHANGE.PURCHASE): tab = index
	if not check(tab >= 0, "the product is on a tab of the shop"): return false
	shop.select_tab(tab)
	await frames(6)
	check(shop._buy(CHANGE.PURCHASE).get("ok", false), "its button answers")
	await frames(4)
	return true

func _characters() -> void:
	var classes := CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "class tables and a new account"): return
	var ids: Array = []
	for row: Array in [["기사확인", 1, 1], ["마검확인", 142, 1], ["요정확인", 2, 2]]:
		var made: Dictionary = store.create_character(row[0], row[1], row[2], classes)
		if not check(made.get("ok", false), "character " + str(row[0])): return
		ids.append(str(made.id))
	for id: String in ids: # every character has been played once
		if not await _enter(id): return
		if id != ids[0]:
			if id == ids[1]: await _one_sex()
			await _leave()
			continue
		await _leave()
	if not await _enter(ids[0]): return
	await _refusals()
	await _buy(ids)

## 마검사 has one sex: refused before anything opens.
func _one_sex() -> void:
	world.inventory[DIAMOND] = 5000
	check(CHANGE.other(world) == 0 and not world.hud.open_gender_change() and str(world.hud.message_label.text).contains("마검사 클래스는 구매할 수 없습니다"), "마검사 cannot buy it: " + str(world.hud.message_label.text))
	check(not world.source_shop.buy_gender_change(2).ok and world.source_gender_id == 1 and int(world.inventory[DIAMOND]) == 5000, "nor past the window")
	world.inventory.erase(DIAMOND)

## A touch on the unlit button asks and says nothing.
func _buy_is_off() -> bool:
	world.hud.message_label.text = ""
	return await press("_buy") and dialog() == null and str(world.hud.message_label.text).is_empty() and window()._ready_to_buy() == false

func _refusals() -> void:
	world.inventory[DIAMOND] = 799
	world.mark_ownership_changed()
	if not await _open_from_shop(): return
	if not check(window() != null and window().is_open(), "the original window opens, also to a short wallet: " + str(world.hud.original_main_ui_status.get("gender_change_window"))): return
	check(await _buy_is_off(), "구 매 is off before a choice")
	await shot("first")
	if not await press("_choose", [1]): return
	check(await _buy_is_off(), "and for the character's own sex")
	if not await press("_choose", [2]): return
	await shot("female")
	if not await press("_buy"): return
	check(dialog() == null and str(world.hud.message_label.text).contains("다이아가 부족"), "799 다이아 are not enough: " + str(world.hud.message_label.text))
	if await press("_show_myth", [true]): await shot("myth")
	if await press("_show_notice", [true]): await shot("notice")
	await press("_show_notice", [false])
	check(not world.source_shop.buy(CHANGE.PURCHASE, 1).ok and world.source_gender_id == 1, "a plain purchase without a chosen sex is refused")
	check(world._save_game(true, {"source_visual_context":{"snapshot":"base508","gender_id":2,"active_card_options":world.source_card_visual_options.duplicate(true)}}) != OK, "no other save stores another sex")

func _buy(ids: Array) -> void:
	world.inventory[DIAMOND] = 2000
	world.mark_ownership_changed()
	check(world._save_game_durable(true) == OK, "2000 다이아 are saved")
	var points: int = int(world.inventory.get("마일리지", 0))
	if not await press("_buy"): return
	if not check(dialog() != null, "구 매 asks first"): return
	await shot("question")
	var unpaid: PackedByteArray = FileAccess.get_file_as_bytes(store.path)
	var before: Dictionary = _records()
	var sha: String = FileAccess.get_sha256(store.path)
	world.equipment_collections.test_save_writer = func(_path: String, _body: Dictionary) -> Error: return ERR_CANT_CREATE
	if not await press("_accept"): return
	world.equipment_collections.test_save_writer = Callable()
	check(world.source_gender_id == 1 and int(world.inventory[DIAMOND]) == 2000 and int(world.inventory.get("마일리지", 0)) == points and FileAccess.get_sha256(store.path) == sha and not world.returning_to_character_lobby and CHANGE._change.is_empty(), "a refused save keeps the 다이아, the points and the sex: %s" % str(world.hud.message_label.text))
	check(world.source_shop.state.purchases.get(str(CHANGE.PURCHASE), []).is_empty() and not world.source_shop.save_blocked, "and counts nothing")
	# Worn 변신 of the class: its picture follows the sex.
	var transform: Dictionary = world.equipped_catalog.get("변신", {})
	evidence["transform"] = str(transform.get("sourceId", ""))
	if not check(window().is_open(), "the window is still open") or not await press("_buy") or not check(dialog() != null, "it asks again"): return
	# Both taps of a double tap reach the question.
	var at: Array = buttons(world.hud, "_accept", [], [])
	for _tap: int in 2:
		for pressed: bool in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 1
			event.position = at[-1]
			event.pressed = pressed
			root.push_input(event, true)
	check(world.source_gender_id == 2 and int(world.inventory[DIAMOND]) == 1200 and int(world.inventory.get("마일리지", 0)) == points + 1600, "paid once: %d 다이아, %d points (%s)" % [int(world.inventory[DIAMOND]), int(world.inventory.get("마일리지", 0)) - points, str(world.hud.message_label.text)])
	check(world.returning_to_character_lobby, "and leaves for the character selection")
	var after: Dictionary = _records()
	check(after[ids[0]] == [2, 2] and after[ids[1]] == before[ids[1]] and after[ids[2]] == before[ids[2]], "only this character's record changed: %s" % [after])
	var old: Node = world
	for _i: int in 240:
		await process_frame
		if not is_instance_valid(old): break
	var lobby: Node = current_scene
	check(lobby != null and lobby.get("status") != null and str(lobby.status.text).contains("클래스 성별 변경 요청으로"), "the character selection says why: " + (str(lobby.status.text) if lobby != null and lobby.get("status") != null else str(lobby)))
	await shot("lobby")
	if lobby != null: lobby.queue_free()
	await frames(4)
	if not await _enter(ids[0]): return
	var shown: Dictionary = world.player.source_visual_context
	check(world.source_gender_id == 2 and int(shown.get("gender_id", 0)) == 2 and int(world.inventory[DIAMOND]) == 1200, "the character comes back as a woman: %s" % str(shown))
	await shot("world")
	var quote: Dictionary = world.source_shop.quote(CHANGE.PURCHASE, 1)
	check(not quote.ok and str(quote.reason).contains("한도") and not world.source_shop.buy_gender_change(1).ok and world.source_gender_id == 2, "once a month: " + str(quote.get("reason")))
	# Next month back again, wearing the class's 신화변신.
	var month: int = int(Time.get_unix_time_from_system()) + 32 * 86400
	world.source_shop.test_clock = func() -> int: return month
	for card: Dictionary in world.catalog_db.get("변신", []):
		if str(card.get("sourceId", "")) == MYTH:
			world.card_draw_fusion.owned.get_or_add("변신", {})[world.CARD_DRAW_FUSION.card_id(card)] = true
			world._equip_catalog("변신", card)
	await frames(10)
	evidence["myth"] = str(world.equipped_catalog.get("변신", {}).get("sourceId", ""))
	var bought: Dictionary = world.source_shop.buy_gender_change(1)
	check(bought.get("ok", false) and world.source_gender_id == 1 and int(world.inventory[DIAMOND]) == 400, "the next month it can be bought again, also while transformed: " + str(bought.get("reason")))
	await _leave()
	check(_records()[ids[0]] == [1, 1], "and an ordinary save keeps it")
	if not await _enter(ids[0]): return
	check(world.source_gender_id == 1 and int(world.player.source_visual_context.get("gender_id", 0)) == 1, "after another start too")
	evidence["myth_after"] = str(world.equipped_catalog.get("변신", {}).get("sourceId", ""))
	await _leave()
	# "각 서버별 매월 1회": the account's other characters share this month's one.
	if not await _enter(ids[2]): return
	world.inventory[DIAMOND] = 2000
	quote = world.source_shop.quote(CHANGE.PURCHASE, 1)
	check(not quote.ok and str(quote.reason).contains("한도") and not world.source_shop.buy_gender_change(1).ok and world.source_gender_id == 2 and int(world.inventory[DIAMOND]) == 2000, "another character of the account cannot buy this month's second: " + str(quote.get("reason")))
	var card: Dictionary = preload("res://scripts/shop/market_card523.gd").state(world.source_shop, CHANGE.PURCHASE)
	check(int(card.limit) == 1 and int(card.used) == 1, "and its shop card shows it used: %s" % str(card))
	world.source_shop.test_clock = func() -> int: return month + 32 * 86400
	check(world.source_shop.quote(CHANGE.PURCHASE, 1).ok, "a later month is open to it")
	world.source_shop.test_clock = Callable()
	world.queue_free()
	await frames(4)
	# An account file of before the change put back: 다이아, count and sex agree.
	var file := FileAccess.open(store.path, FileAccess.WRITE)
	file.store_buffer(unpaid)
	file.close()
	if not await _enter(ids[0]): return
	check(world.source_gender_id == 1 and int(world.inventory[DIAMOND]) == 2000 and _records()[ids[0]] == [1, 1] and world.source_shop.quote(CHANGE.PURCHASE, 1).ok, "a restored older save has the old sex, its 다이아 and its purchase")
	await _leave()
