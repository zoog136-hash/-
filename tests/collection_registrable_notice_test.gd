extends SceneTree
## 컬렉션 등록 가능 알림 (red dot) and 맨 위 정렬 over the original 523 아이템
## 컬렉션 fixture tables (tests/item_book523_test.gd, no original files needed):
## an owned matching item flags its collection registrable in the runtime's
## cached summary, the window lists it first with its row / tab notice, the
## 장비 컬렉션 menu tile shows its dot, and registering clears all of them.
## The summary is cached: a refresh with an unchanged bag does not rescan.
## With --notice-pack=<dir> the original MainMenu_Collection tile's authored
## Panel/Sp_New is switched as well.
const IB = preload("res://tests/item_book523_test.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://tests/pack_profile.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
const HUD = preload("res://scripts/ui/renewal_hud.gd")
const MENU_TILES = preload("res://scripts/ui/original_ui/source_main_menu_tiles.gd")
const ORIGINAL_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int = 0
var failures: Array[String] = []

## The world's bag counters the runtime keys its cache on.
class RevHost extends IB.Host:
	var ownership_revision: int = 0
	var _instance_sync_key: int = 0

## Only the manifest the row notice reads (Atlas_Common Icn_Slot_New).
class NoticePack extends RefCounted:
	var manifest: Dictionary = {"atlases":{WINDOW.NOTICE_ATLAS:{"frames":{"Icn_Slot_New.png":{}}}},"scenes":{}}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COLLECTION_NOTICE_FAIL: ", label)

func _initialize() -> void:
	_run.call_deferred()

## The rows the window keeps answer the red dot as a scan of every card does,
## and only those of the changed items are made again.
func _same_as_full_scan(book: Object, label: String) -> void:
	var kept: Dictionary = book.registrable_summary()
	var scans: int = book.registrable_scans
	var listed: Dictionary = book._listed
	check(not listed.is_empty() and book.listed_projections < listed.size() * 2, label + ": the kept rows were brought up to date, not all made again")
	book._listed = {}
	book.mark_registrable_dirty()
	check(book.registrable_summary() == kept, label + ": the same as a scan of every card")
	book._listed = listed
	book.mark_registrable_dirty()
	book.registrable_summary()
	book.registrable_scans = scans

func _run() -> void:
	_notice_flow()
	_wiring()
	var notice_pack: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--notice-pack="): notice_pack = arg.trim_prefix("--notice-pack=")
	# Pack launch: the installed original UI the autoload selected.
	notice_pack = PACK.ui(notice_pack)
	if not notice_pack.is_empty(): _pack_tile(notice_pack)
	print("COLLECTION_REGISTRABLE_NOTICE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, not notice_pack.is_empty(), "original menu tile notice art", "-- --notice-pack=<UI dir>")))
	quit(1 if not failures.is_empty() else 0)

static func _ids(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return str(row.id))

func _row_dot(window: Object, row: Dictionary) -> bool:
	var spec: Dictionary = window._collection_row(row).spec
	return spec.has("Panel_Itembook/Icon_New") and bool(spec["Panel_Itembook/Icon_New"].get("visible", false)) and not spec["Panel_Itembook/Icon_New"].get("exclude", false)

func _notice_flow() -> void:
	# The host stays outside the tree: the real HUD script is used for its
	# menu-notice method only (its _ready would build the whole HUD).
	var host := RevHost.new()
	host.hud = IB.FakeHud.new()
	host.add_child(host.hud)
	host.item_book523 = IB.TestRuntime.new()
	host.item_book523.test_reader = IB.fixture()
	host.item_book523.configure(host)
	var book = host.item_book523
	host.item_instances = {"8":IB.equipment(502, 4)}
	host.inventory = {"장비#502":1}
	var hud = HUD.new()
	host.add_child(hud)
	var tile := Button.new()
	tile.name = "MenuTile_equipment_collections"
	hud.menu_tiles.append(tile)

	# Nothing registrable: no dot anywhere, rows in their original order.
	check(book.prepare(), "the fixture tables load")
	var summary: Dictionary = book.registrable_summary()
	check(not summary.any and summary.collections.is_empty() and summary.tabs.is_empty(), "a +4 item does not fill a +5 card: nothing registrable")
	check(book.registrable_scans == 1, "the first ask scans once")
	for i: int in 5: book.any_registrable()
	check(book.registrable_scans == 1, "repeated asks with an unchanged bag reuse the cached answer")
	var window := WINDOW.new()
	window._hud = weakref(host.hud)
	var spec: Dictionary = window._spec()
	check(_ids(window._shown) == ["110","100","180","120","160"], "without a registrable row the owned ones (the +4 투구, and its 각인 copy's collection) come first, each group in its original order: " + str(_ids(window._shown)))
	check(spec.has("ListView_Tab/Btn_Identified/Sp_New") and not spec["ListView_Tab/Btn_Identified/Sp_New"].visible and not spec["ListView_Tab/Btn_All/Sp_RedDot"].visible, "no tab notice")
	check(not hud.refresh_collection_menu_notice() and not hud.collection_menu_notice, "no menu notice")
	check(tile.get_node_or_null("CollectionNotice") == null or not tile.get_node("CollectionNotice").visible, "the menu tile dot is not shown")

	# An owned +7 마법 망토 fills card 1001 of collection 100.
	host.item_instances["10"] = IB.equipment(501, 7)
	host.inventory["장비#501"] = 1
	host.ownership_revision += 1
	summary = book.registrable_summary()
	check(summary.any and summary.collections.keys() == ["100"] and summary.tabs.has("Btn_Identified") and summary.tabs.has("Btn_All") and not summary.tabs.has("Btn_Event"), "the owned matching item flags its collection and tabs: " + str(summary))
	check(book.registrable_scans == 2, "a bag change rescans once")
	_same_as_full_scan(book, "after a bag change")
	book.any_registrable()
	check(book.registrable_scans == 2, "and is cached again")
	spec = window._spec()
	check(_ids(window._shown) == ["110","100","180","120","160"], "a bag change moves no row of the open list: " + str(_ids(window._shown)))
	window._forget_places() # As opening it or choosing a tab does.
	spec = window._spec()
	check(_ids(window._shown) == ["100","110","180","120","160"], "the registrable collection is listed first, the rest keep their order: " + str(_ids(window._shown)))
	check(WINDOW.registrable(window._shown[0]) and not WINDOW.registrable(window._shown[1]), "the first row is registrable, the others are not")
	check(spec["ListView_Tab/Btn_Identified/Sp_New"].visible and spec["ListView_Tab/Btn_All/Sp_New"].visible and spec["ListView_Tab/Btn_All/Sp_RedDot"].visible and not spec["ListView_Tab/Btn_Event/Sp_New"].visible and not spec["ListView_Tab/Btn_Dungeon/Sp_New"].visible, "the tabs listing it carry the notice, the others do not")
	window._pack = NoticePack.new()
	check(_row_dot(window, window._shown[0]) and not _row_dot(window, window._shown[1]), "the registrable row shows its Icon_New red dot, another row does not")
	window._pack = null
	check(hud.refresh_collection_menu_notice() and hud.collection_menu_notice, "the menu knows a collection is registrable")
	var dot: Control = tile.get_node_or_null("CollectionNotice")
	check(dot != null and dot.visible and dot.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the 장비 컬렉션 menu tile shows its dot (TWILIGHT tile) and leaves the tap to the tile")
	var source_dot := Node2D.new()
	source_dot.visible = false
	tile.set_meta("source_notice", source_dot)
	hud.refresh_collection_menu_notice()
	check(source_dot.visible and not dot.visible, "an original tile's authored Panel/Sp_New is used instead")

	# The growth96 증표 rows of the same window: a token and an open card.
	var growth_row: Dictionary = {"id":"g1","owner":"growth96","complete":false,"cards":[{"id":"c1","registered":false}]}
	check(WINDOW.registrable(growth_row, 1) and not WINDOW.registrable(growth_row, 0) and not WINDOW.registrable({"id":"x","complete":true,"cards":[{"possible":true}]}), "증표 rows count with a token; complete rows never")
	check(_ids(WINDOW.ranked([{"id":"a","cards":[]},growth_row,{"id":"b","cards":[{"possible":true}]}], 1)) == ["g1","b","a"], "registrable rows move up in their given order")

	# Registering the card clears every notice.
	var offer: Dictionary = book.quote("100", "1001")
	var done: Dictionary = book.execute("100", "1001", int(offer.get("revision", -1)))
	check(done.get("ok", false) and not host.item_instances.has("10"), "the card registers and consumes the item")
	summary = book.registrable_summary()
	check(not summary.any and summary.tabs.is_empty(), "after registering nothing is registrable")
	_same_as_full_scan(book, "after registering")
	spec = window._spec()
	check(_ids(window._shown) == ["100","110","180","120","160"] and not spec["ListView_Tab/Btn_Identified/Sp_New"].visible, "the pressed row stays where it is and the tab notice clears")
	window._pack = NoticePack.new()
	check(not _row_dot(window, window._shown[0]), "the row's red dot clears")
	window._pack = null
	window._forget_places()
	window._spec()
	check(_ids(window._shown) == ["110","100","180","120","160"], "opened again, the row returns to its place: " + str(_ids(window._shown)))
	check(not hud.refresh_collection_menu_notice() and not source_dot.visible, "the menu tile dot clears")
	tile.remove_meta("source_notice")
	hud.refresh_collection_menu_notice()
	check(not dot.visible, "the TWILIGHT dot clears as well")
	var scans: int = book.registrable_scans
	book.mark_registrable_dirty()
	book.any_registrable()
	check(book.registrable_scans == scans + 1, "mark_registrable_dirty forces one rescan")
	source_dot.free()
	tile.free()
	host.free()

func _wiring() -> void:
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud.contains("\tmenu_page.show()\n\t# Opening the menu rescans once (a user action, not a frame); later HUD\n\t# refreshes while it stays open reuse the runtime's cached answer.\n\trefresh_collection_menu_notice(true)"), "opening the menu refreshes the collection notice")
	check(hud.count("if active_section == \"menu\" and is_instance_valid(menu_page) and menu_page.is_visible_in_tree(): refresh_collection_menu_notice()") == 2, "HUD refreshes update it only while the menu is shown")
	check(hud.contains("if tile.get(\"notice\") is Node2D:button.set_meta(\"source_notice\",tile.notice)"), "the original tile's notice node is kept")

func _pack_tile(pack_dir: String) -> void:
	var pack := ORIGINAL_PACK.new()
	check(pack.open(pack_dir, OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")).get("ok", false), "the installed original pack is verified")
	var tiles := MENU_TILES.new()
	tiles.configure(pack)
	var shown: Array[bool] = []
	for notice: bool in [false, true]:
		var built: Dictionary = tiles.tile("equipment_collections", 0, notice)
		if not built.get("ok", false) or not built.get("notice") is Node2D: break
		shown.append((built.notice as Node2D).visible)
		built.scene.free()
	check(shown == [false, true], "the MainMenu_Collection tile's authored Panel/Sp_New follows the notice: " + str(shown))
