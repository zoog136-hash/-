extends "res://tests/source523_npc_local_main_test.gd"
## Original 523 NPC store (Store_All) on the real Main with the original pack:
## the TWILIGHT fallback shop panel is not built when the original window
## opens, bag grid lines and goods rows are built only as they are shown (the
## 소지품 grid once a category is chosen, then the lines in view), and the
## NPC's goods equal a scan of the whole MerchantGoods table. Runs with the
## original pack on a disposable character; otherwise it says it was skipped.
const PRESENCE = preload("res://tests/pack_presence.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const STORE = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const STORAGE = preload("res://scripts/ui/original_ui/source_main_storage_window.gd")

var pack_ran: bool = false
## The CI marker is a list of what failed; the base test only counts.
var failed: Array[String] = []

func check(ok: bool,label: String) -> void:
	super.check(ok,label)
	if not ok: failed.append(label)

func run() -> void:
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_size(root.size)
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	freeze(world)
	if QA.enter_game(world,"기사"):
		await frames()
		if PRESENCE.definitions() and is_instance_valid(world.hud.original_main_ui_controller):
			await QA.wait_for_aden_source(self,world)
			await _exercise(world)
			pack_ran = true
	else:
		check(false,"enter original Main with a fresh character")
	world.queue_free()
	await frames()
	print("STORE_WINDOW_LAZY_ROWS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failed},pack_ran,"rows of the original store window built as they are shown")))
	quit(0 if failures == 0 else 1)

func _exercise(world: TwilightWorld) -> void:
	world.level = 80
	# A full bag: far more Inventory_Slot_Set lines than the store shows.
	for i: int in 120: world.inventory["지연 확인 재료 %03d" % i] = i + 1
	world.mark_ownership_changed()
	var window: RefCounted = await _open(world)
	if window == null: return
	check(world.hud.shop_view == null and world.hud.workspace.content.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(),"the original store opens without building the TWILIGHT shop panel")
	check(window._tab.is_empty() and window._line_pool.is_empty() and int(window.line_stats.built) == 0 and window.bag_rows().is_empty(),"no bag line is built before a category is chosen")
	check(window._set_tab("all").get("ok",false),"the original All category")
	var lines: int = window._bag_line_count()
	var bag: RefCounted = window._bag
	check(lines > STORE.BAG_FIRST_LINES * 2,"the bag needs more lines than are built at first: %d" % lines)
	check(_mounted(window) == range(STORE.BAG_FIRST_LINES) and int(window.line_stats.built) == STORE.BAG_FIRST_LINES,"only the first bag lines are built: %s" % [_mounted(window)])
	# Goods equal the former whole-table scan, in the shown order.
	var runtime: Object = world.source_shop
	var wanted: Dictionary = {}
	for merchant: int in window._merchants:
		for id: Variant in runtime.npc_definitions.records.get(str(merchant),{}).get("goods_ids",[]): wanted[int(id)] = true
	var scanned: Array = []
	for row: Dictionary in runtime.catalog.rows("MerchantGoods"):
		if wanted.has(int(row.ID)) and int(row.get("DialogActionTypeID",0)) == 1: scanned.append(row)
	scanned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("DisplayPriority",0)) < int(b.get("DisplayPriority",0)) or (int(a.get("DisplayPriority",0)) == int(b.get("DisplayPriority",0)) and int(a.ID) < int(b.ID)))
	var shown: Array = window.goods().map(func(entry: Dictionary) -> int: return int(entry.id))
	var expected: Array = scanned.map(func(row: Dictionary) -> int: return int(row.ID)).filter(func(id: int) -> bool: return shown.has(id))
	check(not shown.is_empty() and shown == expected,"the goods are the NPC's MerchantGoods rows in their shown order: %d" % shown.size())
	check(shown.size() == scanned.size() - _refused(world,window,scanned),"no goods row of the NPC is lost")
	var list: RefCounted = window._list
	var goods: int = window.goods().size()
	var first_rows: int = window._goods_built
	check(first_rows >= 1 and list.content.get_child_count() == first_rows,"goods rows are built for the visible list: %d of %d" % [first_rows,goods])
	# A set scroll position is revealed on the next frame.
	bag.content.position.y = bag.bottom
	await process_frame
	var tail: Array = range(window._shown_first,lines)
	check(window._shown_end == lines and tail.size() <= STORE.BAG_FIRST_LINES + 2 and _mounted(window) == range(STORE.BAG_FIRST_LINES) + tail and int(window.line_stats.built) == STORE.BAG_FIRST_LINES + tail.size(),"a jump to the end builds the lines in view, none between: %s of %d" % [_mounted(window),lines])
	var last: Node = window._line_pool.get(lines - 1,{}).get("scene")
	check(is_instance_valid(last) and is_equal_approx(last.position.y,STORE.BAG_ROW_POSITION.y + STORAGE.ROW_PITCH * float(lines - 1)),"the last bag line sits at its own row")
	# Scrolling over the whole bag shows every line, each built once.
	for line: int in lines:
		bag.content.position.y = maxf(bag.bottom,bag.top - STORAGE.ROW_PITCH * float(line))
		window._ensure_bag_lines()
	check(_mounted(window) == range(lines) and int(window.line_stats.built) == lines,"scrolling over the bag builds every line once: %d of %d" % [int(window.line_stats.built),lines])
	# Wheel input on the goods list builds the rows it reveals.
	for step: int in goods:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		window._list_input(wheel)
	check(window._goods_built == goods and list.content.get_child_count() == goods,"scrolling the goods list builds every goods row: %d" % list.content.get_child_count())
	# A refresh keeps the scroll position and its revealed rows.
	window.refresh()
	await process_frame
	check(window._shown_end == lines and window._line_pool.has(lines - 1) and window._goods_built == goods,"a refresh at the list ends shows the revealed rows")
	check(int(window.line_stats.built) == 0 and int(window.line_stats.reused) >= tail.size(),"and keeps the bag lines it had built: %s" % [window.line_stats])
	world.hud._close_workspace()
	await frames()
	check(not window.is_open(),"the store closes")

## The lines whose built row is attached at its own place, in order.
func _mounted(window: RefCounted) -> Array:
	var shown: Array = window._line_pool.keys().filter(func(line: int) -> bool:
		var scene: Variant = window._line_pool[line].scene
		return is_instance_valid(scene) and scene.get_parent() == window._bag.content and is_equal_approx(scene.position.y,STORE.BAG_ROW_POSITION.y + STORAGE.ROW_PITCH * float(line)))
	shown.sort()
	return shown if shown.size() == window._bag.content.get_child_count() else [-1,window._bag.content.get_child_count()]

func _refused(world: TwilightWorld, window: RefCounted, rows: Array) -> int:
	# Rows the window itself filters out (retired items or class problems).
	var count: int = 0
	var catalog: Object = world.source_shop.catalog
	for row: Dictionary in rows:
		var item: Dictionary = catalog.record("ItemClass",int(row.get("ItemClassID",0)))
		if STORE.RETIRED_ITEMS.item(int(row.get("ItemClassID",0))) or not world.source_shop.merchant_class_problem(row,item).is_empty(): count += 1
	return count

func _open(world: TwilightWorld) -> RefCounted:
	# An original merchant NPC whose shop lists more goods than the list shows.
	var runtime: Object = world.source_shop
	var catalog: RefCounted = STORE.ShopCatalog.session()
	runtime.bind_source(catalog)
	var npc_id: int = 0
	var best: int = 0
	for key: String in runtime.npc_definitions.records:
		var merchant: Dictionary = runtime.npc_definitions.records[key]
		var count: int = merchant.get("goods_ids",[]).size()
		if count <= best: continue
		for link: Dictionary in merchant.get("object_links",[]):
			var candidate: int = int(link.get("earth_object_id",0))
			if "shop" in TOWN.actions_for_class(candidate):
				npc_id = candidate
				best = count
				break
	check(npc_id > 0,"an original merchant is linked to a town actor")
	if npc_id <= 0: return null
	var ref: String = "m523npc:%d" % npc_id
	var at: Vector2 = world.player.global_position + Vector2(40,0)
	# A merchant that does not buy: its 소지품 grid shows the whole bag, these
	# made-up materials included (a buyer lists only what it really buys).
	var field := PlayableField.new()
	field.data = {"npc_spawn":[{"id":ref,"name":"[상인] 확인","source523_earth_object_class_id":npc_id,
		"source523_actions":["shop"],"position":[at.x,at.y]}]}
	world.field_map = field
	world.hud.open_npc_shop(ref)
	await frames()
	var window: RefCounted = world.hud.original_main_ui_controller.store_window()
	check(window != null and window.is_open() and world.hud.original_main_ui_status.get("store_window",{}).get("handled",false),"original NPC Store_All opens")
	return window if window != null and window.is_open() else null
