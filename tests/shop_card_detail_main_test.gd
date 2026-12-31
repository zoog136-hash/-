extends SceneTree
## 상점 cards and 상품 상세 on actual Main with the original pack: what a card
## or the popup says is what the purchase rules answer.
## - every listed product: a level or a used-up count shown on the card is the
##   refusal quote() gives, and it ends exactly when the card says;
## - every listed product: the popup's goods against the original text of the
##   product; only the differences listed in KNOWN may exist, so a later rule or
##   data change that makes another product give something else fails here;
## - a real purchase adds the named goods and 마일리지 and moves the count;
## - the draws show every card of the rolled pool with its weight;
## - number-only prices, titles within their box, the magnifier by a real touch,
##   also on a covered card.
## Without the pack only the wording runs (partial). With a display and
## --shop-shots=<absolute dir> it saves pictures (never committed).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const Card = preload("res://scripts/shop/market_card523.gd")
const Window523 = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const MARK = "SHOP_CARD_DETAIL_RESULT"
## 2026-12-24 12:00 KST: the sales with an end are open.
const NOW = 1798081200
const DIAMONDS = "the text and the original rows give 다이아 (Unit 34 Class 2); CashMarket.strip leaves them out of converted cash offers (user decision 2026-11-09, docs/shop/CASH_MARKET523.md)"
const SPELLING = "the same item, spelled another way in the text"
## Purchase id -> [kinds of difference, why].
const KNOWN = {
	110853:[["good"], DIAMONDS], 110913:[["good"], DIAMONDS], 91874:[["good"], DIAMONDS], 99904:[["good"], DIAMONDS],
	85068:[["good"], DIAMONDS], 85118:[["good"], DIAMONDS], 60423:[["good"], DIAMONDS], 54194:[["good"], DIAMONDS],
	107783:[["amount"], "the text says 11개, the product and its name are one"],
	108424:[["content"], "the text describes the class box instead of naming it"],
	110132:[["good"], SPELLING], 53984:[["good"], SPELLING], 92902:[["good"], SPELLING],
	89754:[["good"], "our bag calls 상급 룬 변환석 #226368 룬 변환석"],
	110993:[["content"], "the text repeats the item under itself"],
	84211:[["refused"], "축복의 성수(대) has no shop delivery"], 89634:[["refused"], "축복의 성수(대) has no shop delivery"],
}
const ACCOUNT_WIDE = 85582 # 클래스 성별 변경: once a month for the account, shown with its original text
const PURCHASE = 111424 # 세계수의 주간 성장 재화 패키지, once a week, with 마일리지
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node
var shop: Object
var window: Object
var clock: int = NOW
var popup: GDScript

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_CARD_DETAIL_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func finish() -> void:
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "original shop cards on actual Main")))
	quit(0 if failures.is_empty() else 1)

func wording() -> void:
	check([Card.duration(1), Card.duration(3600), Card.duration(3660), Card.duration(86400), Card.duration(90061)] == ["1분", "1시간 0분", "1시간 1분", "1일 0시간", "1일 1시간"], "times are whole minutes, rounded up")
	check(Array(Card.limit_lines({"limit":4, "unit":71, "level":55})) == ["캐릭터당 매주 4회 구매 가능", "55레벨 이상 구매 가능"], "our own limits in words")
	check(Array(Card.limit_lines({"limit":1, "unit":111, "level":0})) == ["캐릭터당 1회 구매 가능"], "a lifetime count names no period")

## --- The rules ---------------------------------------------------------------

func reason(id: int) -> String:
	var quote: Dictionary = shop.quote(id, 1)
	return "" if quote.get("ok", false) else str(quote.reason)

func rules(ids: Array) -> void:
	var seen: Dictionary = {"level":0, "count":0, "end":0}
	for id: int in ids:
		clock = NOW
		w.level = 99
		var state: Dictionary = Card.state(shop, id)
		if int(state.level) > 0:
			seen.level += 1
			w.level = int(state.level) - 1
			check(window._card_facts(id).off == "구매 가능 레벨 : %d" % int(state.level) and reason(id) == Window523.LEVEL_REASON, "%d is locked below level %d" % [id, int(state.level)])
			w.level = int(state.level)
			check(window._card_facts(id).off.is_empty() and reason(id) != Window523.LEVEL_REASON, "%d opens at level %d" % [id, int(state.level)])
			w.level = 99
		if int(state.limit) > 0:
			seen.count += 1
			var limit: int = int(state.limit)
			shop.state.purchases[str(id)] = [{"at":NOW, "quantity":limit - 1}] if limit > 1 else []
			var counted: String = ("계정한정" if id == ACCOUNT_WIDE else "캐릭한정") + "%d/%d"
			check(window._card_facts(id).number == counted % [limit - 1, limit] and window._card_facts(id).off.is_empty() and reason(id) != Window523.LIMIT_REASON, "%d has one purchase left" % id)
			shop.state.purchases[str(id)] = [{"at":NOW, "quantity":limit}]
			state = Card.state(shop, id)
			check(window._card_facts(id).number == counted % [limit, limit] and not window._card_facts(id).off.is_empty() and reason(id) == Window523.LIMIT_REASON, "%d is used up" % id)
			if int(state.unit) == Card.LIFETIME: check(int(state.again) < 0, "%d never starts over" % id)
			else:
				clock = NOW + int(state.again) - 1
				var held: bool = reason(id) == Window523.LIMIT_REASON
				clock += 1
				check(int(state.again) > 0 and held and reason(id) != Window523.LIMIT_REASON, "%d starts over after %d s" % [id, int(state.again)])
				check(window._card_facts(id).off.is_empty(), "%d: the cover goes with it" % id)
			shop.state.purchases.erase(str(id))
			clock = NOW
		if int(state.end) >= 0:
			seen.end += 1
			clock = NOW + int(state.end) - 1
			var open: bool = shop.served_here(id)
			clock += 1
			check(open and not shop.served_here(id), "%d ends after %d s" % [id, int(state.end)])
			clock = NOW
	evidence["rules"] = seen
	check(seen.level > 0 and seen.count > 0 and seen.end > 0, "levels, counts and sale ends are listed (%s)" % str(seen))

## --- The original text against the real goods ---------------------------------

static func plain(value: String) -> String:
	for part: String in [" ", "·", ",", "(각인)"]: value = value.replace(part, "")
	return value

## "이름 N개" -> [name, amount] (1 without a number).
static func named(line: String) -> Array:
	var found: RegExMatch = RegEx.create_from_string("^(.*?)\\s*\\(?([\\d,]+)\\s*(개|장|회)\\)?$").search(line)
	return [found.get_string(1), int(found.get_string(2).replace(",", ""))] if found != null else [line, 1]

## The goods the text promises: {goods: [line], contents: [line], choices: [name]}.
static func promised(description: String) -> Dictionary:
	var result: Dictionary = {"goods":[], "contents":[], "choices":[]}
	var choosing: bool = false
	for raw: String in description.replace("\r", "").get_slice("[구매 제한]", 0).split("\n"):
		var line: String = raw.strip_edges()
		if line.is_empty() or line.begins_with("[지급품"): continue
		if line.contains("상자 개봉 시"): choosing = true
		elif line.begins_with("선택하여"): choosing = false
		elif choosing: result.choices.append(named(line.trim_suffix(",").strip_edges().trim_suffix("를").trim_suffix("을"))[0])
		elif line[0] in "①②③④⑤": result.goods.append(line.substr(1).strip_edges())
		elif line.begins_with("- "): result.contents.append(line.substr(2).strip_edges())
		elif not line.begins_with("(") and not line.begins_with("제한 사항") and not line.contains("착용 불가") and not line.begins_with("사용") and not line.begins_with("제작 비법서") and not line.contains("등급"): result.goods.append(line)
	return result

static func holds(entries: Array, line: String) -> String:
	for entry: Dictionary in entries:
		if plain(str(entry.name)) == plain(line) and int(entry.amount) == 1: return "ok"
	var wanted: Array = named(line)
	for entry: Dictionary in entries:
		if plain(str(entry.name)) == plain(str(wanted[0])): return "ok" if int(entry.amount) == int(wanted[1]) else "amount"
	return "missing"

func differences(id: int, made: Dictionary) -> Array:
	if not made.ok: return ["refused"]
	var text: String = str(shop.catalog.market_offer(id).description)
	var found: Dictionary = {}
	if not made.draw.is_empty():
		var range_text: RegExMatch = RegEx.create_from_string("(\\S+)~(\\S+) 등급 \\S+ 뽑기 (\\d+)회").search(text)
		var grades: Array = popup.GRADES.filter(func(grade: String) -> bool: return made.draw.chances.any(func(row: Dictionary) -> bool: return row.grade == grade))
		if range_text == null or [range_text.get_string(1), range_text.get_string(2)] != [grades[0], grades[-1]] or int(range_text.get_string(3)) != int(made.draw.count): found["draw"] = true
		return found.keys()
	var said: Dictionary = promised(text)
	var goods: Array = made.goods.filter(func(good: Dictionary) -> bool: return good.name != "마일리지")
	for line: String in said.goods:
		var answer: String = holds(goods, line)
		if answer != "ok": found["amount" if answer == "amount" else "good"] = true
	if said.goods.size() < goods.size(): found["good"] = true
	var fixed: Array = []
	var choices: Array = []
	for good: Dictionary in goods:
		fixed.append_array(good.fixed)
		choices.append_array(good.choices)
	for line: String in said.contents:
		if holds(fixed, line) != "ok": found["content"] = true
	if not said.contents.is_empty() and said.contents.size() != fixed.size(): found["content"] = true
	if not said.choices.is_empty() and said.choices.map(plain) != choices.map(func(entry: Dictionary) -> String: return plain(str(entry.name))):
		var left: Array = said.choices.map(plain)
		var right: Array = choices.map(func(entry: Dictionary) -> String: return plain(str(entry.name)))
		left.sort(); right.sort()
		if left != right: found["choice"] = true
	return found.keys()

func texts(ids: Array) -> void:
	var gone: Array = []
	for id: int in ids:
		var made: Dictionary = popup.contents(shop, id)
		if id == ACCOUNT_WIDE:
			var own: String = "\n".join(popup.lines_of(made, Card.state(shop, id)))
			check(own == str(shop.catalog.market_offer(id).description).replace("\r", "") and own.contains("각 서버별 매월 1회") and own.contains("마검사 제외"), "클래스 성별 변경 shows its original text")
			continue
		var found: Array = differences(id, made)
		var known: Array = KNOWN[id][0] if KNOWN.has(id) else []
		check(found.all(func(kind: String) -> bool: return kind in known), "%d %s: the goods are those of the original text (%s; %s)" % [id, str(shop.catalog.market_offer(id).name), str(found), str(made.goods)])
		if KNOWN.has(id) and found.is_empty(): gone.append(id)
		var lines: PackedStringArray = popup.lines_of(made, Card.state(shop, id))
		check(lines.size() > 1 and (not made.ok or not popup.UNAVAILABLE in lines), "%d has a detail text" % id)
		for word: String in ["계정", "서버", "매일"]:
			if word != "매일" or int(Card.state(shop, id).unit) != 61: check(not "\n".join(lines).contains(word), "%d names no limit this game does not have (%s)" % [id, word])
	evidence["known_differences_gone"] = gone

## --- Draws ---------------------------------------------------------------------

func draws(ids: Array) -> void:
	var count: int = 0
	for id: int in ids:
		var plan: Dictionary = shop._products(shop.catalog.market_offer(id), 1).get("draw", {})
		if plan.is_empty(): continue
		count += 1
		check(plan.pools.size() == 1, "%d draws from one pool: its shares add up to 100%% (%d)" % [id, plan.pools.size()])
		var rolled: Dictionary = {}
		for pool: String in plan.pools:
			for candidate: Dictionary in plan.pools[pool]: rolled[str(candidate.entry.record.name)] = int(rolled.get(str(candidate.entry.record.name), 0)) + int(candidate.weight)
		var rows: Array = popup.pool_chances(plan)
		var shown: Dictionary = {}
		var whole: float = 0.0
		for row: Dictionary in rows:
			shown[str(row.name)] = int(shown.get(str(row.name), 0)) + int(row.weight)
			whole += float(row.percent)
		check(shown == rolled and absf(whole - 100.0) < 0.0001, "%d shows every card of its pool with the rolled weight (%d cards, %f%%)" % [id, rows.size(), whole])
	evidence["draws"] = count
	check(count == 23, "23 draws are listed (%d)" % count)

## --- The window ----------------------------------------------------------------

func text_of(scene: Node, offset: int) -> String:
	var node: Variant = scene.source_nodes.get(offset)
	return str(node.get_meta("source_text").original_options.text) if node is Node and node.is_visible_in_tree() and node.has_meta("source_text") else ""

func cards(ids: Array) -> void:
	var panel: Object = window._panel.get_ref()
	var by_id: Dictionary = {}
	for entry: Dictionary in panel.get("entries"):
		if str(entry.get("source_table", "")) == Window523.MARKET: by_id[int(entry.id)] = entry
	var shrunk: int = 0
	for id: int in ids:
		var made: Dictionary = window._card(by_id[id], panel)
		if not check(made.get("ok", false), "%d has a card" % id): continue
		root.add_child(made.scene)
		var price: String = text_of(made.scene, Window523.PRICE)
		check(RegEx.create_from_string("^[0-9,억만]+$").search(price) != null and made.scene.source_nodes[Window523.PAYMENT_ICON].visible, "%d: the price is a number beside its currency picture (%s)" % [id, price])
		var title: Node2D = made.scene.source_nodes[Window523.TITLE]
		var label: Object = title.get_meta("source_text")
		var width: float = label.original_font.get_string_size(str(label.original_options.text), HORIZONTAL_ALIGNMENT_LEFT, -1, int(label.original_options.fontSize)).x
		if title.scale.x < 0.999: shrunk += 1
		check(width * title.scale.x <= Window523.TITLE_WIDTH + 0.5, "%d: the name fits its box (%.0f)" % [id, width * title.scale.x])
		made.scene.free()
	evidence["shrunk_titles"] = shrunk
	for offset: int in Window523.WIDENED:
		var page: Object = window._scene.project_player([Window523.TAB_PROJECT]).player
		check(page.source_nodes[offset].get_meta("source_image").size == Window523.WIDENED[offset], "page node %d spans the wider list" % offset)

func index_of(id: int) -> int:
	for index: int in window.products.size():
		if int(window.products[index].id) == id: return index
	return -1

func show_product(id: int) -> Node2D:
	for index: int in window.tabs.size():
		if not id in window.tabs[index].products: continue
		window._tab_moved = 0.0
		window.select_tab(index)
		@warning_ignore("integer_division")
		window._scroll = clampf(-Window523.COLUMN_WIDTH * float(index_of(id) / 2), window._scroll_min, 0.0)
		window._content.position.x = window._scroll
		window._sync_cards()
		window._moved = 0.0
	await frames(3)
	return window._cards.get(index_of(id))

func touch(scene: Node, offset: int) -> void:
	var button: Object = scene.source_nodes[offset].get_meta("source_button")
	var area: Control = button._input_area
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(4)

func detail_open() -> bool:
	return window.detail != null and window.detail.is_open()

## As the phone's display server sends it (tests/back_key_main_test.gd).
func back() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	root.go_back_requested.emit()
	await frames(6)

func popup_touch(suffix: String) -> void:
	var found: Dictionary = window.detail._locate(window.detail._scene, window.detail._out, suffix)
	await touch(found.player, found.offset)

func picture(name: String) -> void:
	var dir: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shop-shots="): dir = argument.trim_prefix("--shop-shots=")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))

func live() -> void:
	await picture("list")
	# A level that is missing: covered before the tap, told by the tap.
	w.level = 60
	window.refresh()
	var locked: Node2D = await show_product(85958)
	check(text_of(locked, Window523.SLOT_OFF_TEXT) == "구매 가능 레벨 : 65", "a missing level covers the card (%s)" % text_of(locked, Window523.SLOT_OFF_TEXT))
	await picture("locked")
	var refused: Dictionary = window._buy(85958)
	check(refused.get("refused") == "구매 가능 레벨 : 65" and w.hud.message_label.text == "구매 가능 레벨 : 65", "the tap names the level (%s)" % str(refused))
	await touch(locked, Window523.TOOLTIP)
	check(detail_open() and window.detail.offer_id == 85958, "the magnifier works on a covered card")
	check(window.detail.chances.size() > 0 and window.detail.body.contains("65레벨 이상 구매 가능") and window.detail.body.contains("1장"), "a draw names its count and level (%s)" % window.detail.body)
	await picture("detail_text")
	await popup_touch("Tab_Probability/Btn_Probability_Off")
	check(detail_open() and window.detail._chance_tab and window.detail.last_result.filled.rows == window.detail.chances.size(), "확률 정보 lists every card")
	await picture("detail_chance")
	await popup_touch("Nd_Info_Detail/Btn_Close")
	check(not detail_open() and window.is_open(), "only the popup closes")
	w.level = 65
	window.refresh_times()
	check(text_of(window._cards[index_of(85958)], Window523.SLOT_OFF_TEXT).is_empty(), "the level is seen at the next refresh")
	# A real purchase, then the used-up week.
	w.level = 99
	w.inventory["다이아"] = 1000000
	var card: Node2D = await show_product(PURCHASE)
	check(text_of(card, Window523.NUMBER_TEXT) == "캐릭한정0/1" and text_of(card, Window523.SLOT_OFF_TEXT).is_empty(), "nothing bought yet (%s)" % text_of(card, Window523.NUMBER_TEXT))
	check(text_of(card, Window523.TIME_TEXT).begins_with("판매종료까지 "), "the sale end is told (%s)" % text_of(card, Window523.TIME_TEXT))
	var made: Dictionary = popup.contents(shop, PURCHASE)
	var points: int = int(w.inventory.get("마일리지", 0))
	var before: Dictionary = w.inventory.duplicate()
	var bought: Dictionary = window.purchase(1, PURCHASE)
	check(bought.get("ok") == true and bought.get("delivered") == true, "bought (%s)" % str(bought.get("reason")))
	if is_instance_valid(window._receipt) and window._receipt.has_method("dismiss"): window._receipt.dismiss()
	await frames(3)
	check(int(w.inventory.get("마일리지", 0)) - points == Card.mileage(shop.catalog.market_offer(PURCHASE)) and Card.mileage(shop.catalog.market_offer(PURCHASE)) > 0, "the 마일리지 on the card is added (%d)" % (int(w.inventory.get("마일리지", 0)) - points))
	for good: Dictionary in made.goods:
		var gained: int = 0
		for name: String in w.inventory:
			if name == good.name or name.begins_with(str(good.name) + " · 원본#"): gained += int(w.inventory[name]) - int(before.get(name, 0))
		check(gained == int(good.amount), "%s ×%d is given (%d)" % [good.name, int(good.amount), gained])
	card = await show_product(PURCHASE)
	var off: String = text_of(card, Window523.SLOT_OFF_TEXT)
	check(off.begins_with("재구매까지 ") and text_of(card, Window523.NUMBER_TEXT) == "캐릭한정1/1", "a used-up count covers the card with its time (%s)" % off)
	await picture("used_up")
	check(str(window._buy(PURCHASE).get("refused", "")) == off, "the tap tells the same time")
	await touch(card, Window523.TOOLTIP)
	check(detail_open(), "the magnifier works on a used-up card")
	await picture("detail_goods")
	# The phone's back button: the popup first, then the shop.
	var place: Array = [window.tab, window._scroll]
	await back()
	check(not detail_open() and window.is_open() and [window.tab, window._scroll] == place, "back closes only the popup (tab and place %s)" % str([window.tab, window._scroll]))
	await back()
	check(not window.is_open() and w.hud.get_node("Root").get_node_or_null("TwilightConfirmation") == null, "the next back closes the shop and nothing else")
	if not window.is_open(): w.hud.open_shop()
	await frames(4)
	await show_product(PURCHASE)
	clock = NOW + int(Card.state(shop, PURCHASE).again)
	window.refresh_times()
	await frames(2)
	check(text_of(window._cards[index_of(PURCHASE)], Window523.SLOT_OFF_TEXT).is_empty(), "the card opens when the week is over")
	# The sale ends while the window is open.
	clock = NOW
	clock = NOW + int(Card.state(shop, PURCHASE).end)
	window.refresh_times()
	await frames(2)
	check(index_of(PURCHASE) < 0 and window.is_open(), "an ended sale leaves the list")
	clock = NOW
	window.open(window._parent.get_ref(), window._panel.get_ref())
	await show_product(54194)
	await picture("long_name")
	window.open_detail(54194)
	check(detail_open(), "the popup is open again")
	w.hud._close_workspace()
	await frames(2)
	check(not detail_open() and not window.is_open(), "closing the shop closes the popup")

func run() -> void:
	quit_on_go_back = false
	wording()
	if not PRESENCE.definitions():
		finish()
		return
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"):
		finish()
		return
	await QA.wait_for_aden_source(self, w)
	w.set_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	shop = w.source_shop
	shop.test_clock = func() -> int: return clock
	w.level = 99
	w.hud.open_shop()
	await frames(8)
	window = w.hud.original_main_ui_controller._shop_window
	if not check(window != null and window.is_open(), "the original shop window opens"):
		finish()
		return
	check(not ResourceLoader.has_cached(Window523.DETAIL_SCRIPT), "the popup is not loaded with the shop")
	popup = load(Window523.DETAIL_SCRIPT)
	var ids: Array = []
	for entry: Dictionary in window.tabs:
		for id: int in entry.products: ids.append(id)
	evidence["products"] = ids.size()
	rules(ids)
	texts(ids)
	draws(ids)
	cards(ids)
	await live()
	ran = true
	finish()
