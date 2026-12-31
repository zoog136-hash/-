extends SceneTree
## The shop's listed offers are kept between openings (source523_shop_panel
## _listing) and read again only when something they depend on changes: the
## catalogue, the server, the calendar, or a sale window's edge. The first
## opening decodes two pages beside the reading; the columns beyond the view
## follow card by card.
## Actual Main with the 523 pack: what is shown is always what a fresh reading
## gives, in the same order, also right before and after an edge, with the
## clock set back, and on another server; a purchase changes no list.
## Without the pack only the rule for keeping nothing runs (partial).
const PANEL = preload("res://scripts/ui/source523_shop_panel.gd")
const SHOP = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node
var rt: Object

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_LISTING_FAIL ", label)
	return ok

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func run() -> void:
	var bare: Control = PANEL.new()
	check(bare._listing_key().is_empty(), "without a catalogue or a shop nothing is kept")
	bare.free()
	if PRESENCE.definitions(): await on_main()
	print("SHOP_LISTING_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "the kept list of the original shop on actual Main")))
	quit(0 if failures.is_empty() else 1)

func shop() -> RefCounted:
	return w.hud.original_main_ui_controller._shop_window

## What the window lists: tab, its name and its offers in order.
func shown() -> Array:
	return shop().tabs.map(func(tab: Dictionary) -> Array: return [tab.id, tab.name, tab.products.duplicate()])

func open_shop() -> Array:
	w.hud.open_shop()
	return shown()

func close_shop() -> void:
	shop().close()
	w.hud._close_workspace()
	await frames(3)

## The same shop read anew, as before this change.
func fresh() -> Array:
	var kept: Dictionary = PANEL._listing
	PANEL._listing = {}
	var result: Array = open_shop()
	await close_shop()
	PANEL._listing = kept
	return result

func at(moment: int) -> void:
	rt.test_clock = func() -> int: return moment

func on_main() -> void:
	root.size = Vector2i(2000, 897)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main"): return
	await frames(30)
	rt = w.source_shop
	var ui: Variant = w.hud.get("original_main_ui_controller")
	if not is_instance_valid(ui) or not ui.can_open_shop_window(): return
	ran = true
	PANEL._listing = {}
	var first: Array = open_shop()
	var window: RefCounted = shop()
	var built: int = window._cards.size()
	check(not first.is_empty() and built > 0 and built < 12 and window._filling, "the columns in view stand first: %d" % built)
	await frames(30)
	check(window._cards.size() == 12 and not window._filling, "the others follow: %d" % window._cards.size())
	await close_shop()
	var kept: Dictionary = PANEL._listing
	check(kept.get("entries", []).size() > 100 and kept.has("tabs"), "the list is kept with its tabs")
	evidence["offers"] = kept.entries.size()
	check(open_shop() == first and is_same(PANEL._listing, kept), "the next opening shows the kept list")
	await close_shop()
	check(await fresh() == first, "as a fresh reading gives it")
	# A purchase, another character level, a changed wallet: the same list.
	w.level = 1
	w.inventory["다이아"] = 100000
	check(open_shop() == first and is_same(PANEL._listing, kept), "nothing of the character is in it")
	await close_shop()
	# Every edge of a sale window.
	var now: int = rt._now()
	var span: Array = kept.span
	var moments: Dictionary = {}
	var moment: int = now
	for step: int in 4:
		at(moment)
		PANEL._listing = {}
		open_shop()
		await close_shop()
		var reach: Array = PANEL._listing.span
		check(int(reach[0]) <= moment and moment < int(reach[1]), "the span holds its own moment")
		for edge: int in [int(reach[0]) - 1, int(reach[0]), int(reach[1]) - 1, int(reach[1])]:
			if absi(edge) < (1 << 40): moments[edge] = true
		moment = int(reach[0]) - 1 if absi(int(reach[0])) < (1 << 40) else moment
	check(moments.size() >= 4, "sale windows have edges: %d" % moments.size())
	var lists: Dictionary = {}
	for moved: int in moments.keys() + [now, now - 400 * 86400, now + 400 * 86400]:
		at(moved)
		var seen: Array = open_shop()
		await close_shop()
		var anew: Array = await fresh()
		check(seen == anew, "at %d the kept list is the fresh one" % moved)
		lists[hash(anew)] = true
	evidence["different lists"] = lists.size()
	check(lists.size() > 1, "the clock does change the list: %d lists" % lists.size())
	rt.test_clock = Callable()
	# Another server, another calendar.
	var server: Dictionary = rt.server_context.duplicate(true)
	var calendar: Variant = rt.calendar_offset_minutes
	for other: Array in [[{"world_no":2,"region":"KR"},calendar],[{"world_no":1,"region":"TW"},calendar],[server,0],[server,540],[server,null]]:
		rt.server_context = other[0]
		rt.calendar_offset_minutes = other[1]
		var seen: Array = open_shop()
		await close_shop()
		check(seen == await fresh(), "server %s, calendar %s: the kept list is the fresh one" % [str(other[0]), str(other[1])])
	rt.server_context = server
	rt.calendar_offset_minutes = calendar
	check(open_shop() == first, "and back again the first one")
	await close_shop()
	w.queue_free()
	await frames(3)
