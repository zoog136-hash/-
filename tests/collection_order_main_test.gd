extends SceneTree
## 컬렉션 정렬 (user request 2027-01-01): "컬랙션은 강화단계가 아직 도달안했어도
## 보유중인장비면 위로 / 강화단계도달한건 맨위로 / 완성된건 맨아래로 정렬해".
## Actual Main with the 523 pack: every tab, search and filter of the original
## 아이템 컬렉션 window lists registrable, owned, other and completed rows in
## this order, an open list keeps its rows in place, and the card collections
## put the completed ones last. Without the pack nothing runs (skipped marker).
const MARK := "COLLECTION_ORDER_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN := {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var book: Variant
var win: Object

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COLLECTION_ORDER_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if PRESENCE.definitions(): await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("groups"), "the collection lists on actual Main")))
	quit(0 if failures.is_empty() else 1)

func give(option: Dictionary, enchant: int) -> String:
	var before: Dictionary = w.item_instances
	if not INV.commit(w, [{"item_class_id": int(option.item_class_id), "amount": 1, "bless_raw": maxi(1, int(option.bless)), "enchant": enchant}], ORIGIN): return ""
	for uid: String in w.item_instances: if not before.has(uid): return uid
	return ""

## What the user asked, worked out from the bag and the original cards alone.
func expected(row: Dictionary) -> int:
	if row.complete: return 3
	if row.owner != "item_book523": return 2
	var best: int = 2
	for card: Dictionary in book.source.registration(row.id).cards:
		if book.card_registered(row.id, str(card.id)): continue
		if book.quote(row.id, str(card.id)).get("ok", false): return 0
		for option: Dictionary in card.items:
			for uid: String in w.item_instances:
				var record: Dictionary = w.item_instances[uid].get("record", {})
				if int(record.get("source_item_class_id", 0)) == int(option.item_class_id) or book.match_key(str(record.get("name", ""))) == book.match_key(book.source.item_name(int(option.item_class_id))): best = 1
	return best

func ids() -> Array: return win._shown.map(func(row: Dictionary) -> String: return str(row.id))

func ordered(where: String, known: Dictionary) -> void:
	var original: Array = win._tab_rows.map(func(row: Dictionary) -> String: return str(row.id))
	var place: Dictionary = {}
	for i: int in original.size(): place[original[i]] = i
	var last: Array = [-1, -1, -1]
	var wrong: Array = []
	for row: Dictionary in win._shown:
		if not known.has(row.id): known[row.id] = expected(row)
		var at: Array = [known[row.id], int(row.required) - int(row.registered) if win.state == 1 else 0, place[str(row.id)]]
		if not last < at: wrong.append([row.id, last, at])
		last = at
	check(wrong.is_empty() and not win._shown.is_empty(), "%s: registrable, owned, other, completed, each in the original order: %s" % [where, str(wrong.slice(0, 4))])

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main"): return
	w.set_process(false); w.level = 90
	for i: int in 10: await process_frame
	book = w.item_book523
	if not check(book.ready(), "the collection tables are read"): return
	# One row for each kind, far down the original order.
	var rows: Array = book.source.tab_rows("Btn_All")
	var used: Dictionary = {}
	var picked: Dictionary = {}
	for at: int in range(rows.size() - 1, 0, -1):
		var raw: Dictionary = rows[at]
		if raw.cards.any(func(card: Dictionary) -> bool: return card.items.any(func(o: Dictionary) -> bool: return used.has(int(o.item_class_id)))): continue
		var first: Dictionary = raw.cards[0].items[0]
		var kind: String = ""
		if not picked.has("complete") and raw.cards.size() == 1 and int(first.amount) == 1: kind = "complete"
		elif not picked.has("worn") and raw.cards.size() > 1 and int(first.amount) == 1 and str(w.source_item_definition(int(first.item_class_id)).get("native_record", {}).get("slot", "")) in ["weapon", "armor", "helmet", "gloves", "boots", "cloak"]: kind = "worn"
		elif not picked.has("ready") and raw.cards.size() > 1 and int(first.amount) == 1: kind = "ready"
		elif not picked.has("short") and raw.cards.size() > 1 and int(first.enchant) > 1: kind = "short"
		elif not picked.has("locked") and raw.cards.size() > 1 and int(first.amount) == 1: kind = "locked"
		if kind.is_empty(): continue
		var uid: String = give(first, int(first.enchant) - (1 if kind == "short" else 0))
		if uid.is_empty(): continue
		if kind in ["complete", "ready", "locked", "worn"] and not book.quote(str(raw.id), str(raw.cards[0].id)).get("ok", false): continue
		for card: Dictionary in raw.cards:
			for option: Dictionary in card.items: used[int(option.item_class_id)] = true
		picked[kind] = {"cid": str(raw.id), "card": str(raw.cards[0].id), "uid": uid}
		if picked.size() == 5: break
	if not check(picked.size() == 5, "one collection for each kind: %s" % str(picked.keys())): return
	# 각인: the other item of the same name, which this collection never takes.
	var named: Dictionary = {}
	for raw: Dictionary in rows:
		for card: Dictionary in raw.cards:
			for option: Dictionary in card.items: named.get_or_add(book.match_key(book.source.item_name(int(option.item_class_id))), {})[int(option.item_class_id)] = true
	for raw: Dictionary in rows:
		if raw.cards.any(func(card: Dictionary) -> bool: return card.items.any(func(o: Dictionary) -> bool: return used.has(int(o.item_class_id)))): continue
		var twins: Dictionary = named[book.match_key(book.source.item_name(int(raw.cards[0].items[0].item_class_id)))]
		for twin: int in twins:
			if raw.cards.any(func(card: Dictionary) -> bool: return card.items.any(func(o: Dictionary) -> bool: return int(o.item_class_id) == twin)): continue
			if picked.has("engraved") or give({"item_class_id": twin, "bless": 1}, 0).is_empty(): continue
			picked["engraved"] = {"cid": str(raw.id), "names": [book.source.item_name(int(raw.cards[0].items[0].item_class_id)), book.source.item_name(twin)]}
		if picked.has("engraved"): break
	if not check(picked.has("engraved"), "the 각인 item of a plain slot is owned"): return
	evidence["engraved"] = picked.engraved.names
	check(book.execute(picked.complete.cid, picked.complete.card, int(book.state.revision)).get("completed", false), "one collection is completed")
	w.ui_preferences.get_or_add("item_locks", {})[str(w.item_instances[picked.locked.uid].name) + "@@@" + str(picked.locked.uid)] = true
	w.equipped_items["weapon"] = {"instance_id": picked.worn.uid}
	book.mark_registrable_dirty()
	var ranks: Dictionary = {}
	w.hud.open_equipment_collections()
	win = w.hud.original_main_ui_controller.feature_window("item_book")
	if not check(win != null and win.is_open(), "the original window opens: %s" % str(w.hud.original_main_ui_status.get("item_book_window"))): return
	for i: int in 30: await process_frame
	var known: Dictionary = {}
	ordered("전체", known)
	for kind: String in picked: ranks[kind] = known.get(picked[kind].cid)
	check(ranks == {"complete": 3, "ready": 0, "short": 1, "worn": 1, "locked": 1, "engraved": 1}, "each kind is in its group: %s" % str(ranks))
	var groups: Array = [0, 0, 0, 0]
	for row: Dictionary in win._shown: groups[known[row.id]] += 1
	evidence["groups"] = groups
	check(ids()[-1] == picked.complete.cid, "the completed one is the very last")
	# The cards of a row stay as the original lists them.
	check(win._shown.all(func(row: Dictionary) -> bool: return row.owner != "item_book523" or row.cards.map(func(c: Dictionary) -> String: return c.id) == book.source.registration(row.id).cards.map(func(c: Dictionary) -> String: return str(c.id))), "the slots of a row keep their original order")
	for tab: String in win.TABS:
		win._select_tab(tab)
		if not win._tab_rows.is_empty(): ordered(tab, known)
	win._select_tab("Btn_All")
	win._query = "의"; win._restage(); ordered("search", known)
	win._query = ""
	for state: int in [1, 2, 3]:
		win.state = state; win._restage()
		if not win._shown.is_empty(): ordered(win.STATES[state], known)
	win.state = 0
	var effects: Array = win._filter_data.effects
	win._effect_ids.assign([int(effects[0].id)]); win._restage(); ordered("effect filter", known)
	win._effect_ids.clear(); win._restage()
	# An open list keeps its rows, its scroll and its selection.
	var before: Array = ids()
	win._selected_slot.assign([picked.ready.cid, picked.ready.card])
	var key: String = win._scrolls.keys().filter(func(k: String) -> bool: return k.ends_with(win.COLLECTION_LIST))[0]
	win._scroll_to(key, -120.0)
	var projected: int = book.listed_projections
	check(book.execute(picked.ready.cid, picked.ready.card, int(book.state.revision)).get("ok", false), "the ready card is registered")
	win.refresh()
	check(ids() == before and is_equal_approx(float(win._scrolls[key].value), -120.0), "registering moves no row and no scroll")
	check(book.listed_projections - projected < 60, "only the collections of the spent item are read again: %d of %d" % [book.listed_projections - projected, before.size()])
	win._select_tab("Btn_Event"); win._select_tab("Btn_All")
	known.clear()
	ordered("after choosing a tab", known)
	check(ids() != before, "choosing a tab puts the rows in their new places")
	win._close_requested()
	await cards()
	w.queue_free()
	for i: int in 3: await process_frame

## 변신 / 인형 / 성물: the runtime completes them by itself, so there is no
## registrable group; the completed ones are last, 즐겨찾기 first in each part.
func cards() -> void:
	var shown: Dictionary = {}
	for category: String in ["변신", "마법인형", "성물"]:
		w.hud.open_normal_card_collections(category)
		var list: Object = w.hud.original_main_ui_controller.feature_window("card_collection")
		if not check(list != null and list.is_open(), "%s collections open" % category): continue
		var rows: Array = list._rows
		if not check(rows.size() > 6, "%s has collections" % category): continue
		# The view alone is marked: ownership and effects are not touched.
		for i: int in [0, 3, 4]: rows[i]["completed"] = true
		if "_done" in list: list._done.clear()
		var marks: Dictionary = w.ui_preferences.get_or_add(list.BOOKMARK_KEY, {})
		marks[category] = [str(rows[3].id), str(rows[5].id)]
		var want: Array = [rows[5]] + rows.filter(func(row: Dictionary) -> bool: return not row.completed and row != rows[5]) + [rows[3]] + rows.filter(func(row: Dictionary) -> bool: return row.completed and row != rows[3])
		var got: Array = list._filtered()
		check(got.map(func(row: Dictionary) -> String: return str(row.id)) == want.map(func(row: Dictionary) -> String: return str(row.id)), "%s: completed last, 즐겨찾기 first in each part" % category)
		rows[6]["completed"] = true
		check(list._filtered().map(func(row: Dictionary) -> String: return str(row.id)) == got.map(func(row: Dictionary) -> String: return str(row.id)), "%s: a collection completed meanwhile stays in place" % category)
		marks.erase(category)
		shown[category] = rows.size()
		list.close()
	evidence["cards"] = shown
