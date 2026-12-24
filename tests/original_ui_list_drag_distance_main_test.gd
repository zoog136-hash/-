extends SceneTree
## A list follows the finger 1:1 on actual Main with the original 523 pack,
## whichever way the drag reaches it: a press on a row button goes through the
## native router, a press beside the buttons through the list's own gui_input.
## The gui events are control-local already; the handlers divided them by the
## window scale once more, so 60 px of finger moved the rows 56 px.
##   -- --source523-pack=<installed pack>
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FINGER := 60.0
## [menu route, scene, ListView/ScrollView offset, routes that must be found].
const LISTS: Array = [
	["quests","UI/Quest/Quest_Tab_Main.csb",1912,["router","gui"]],
	["shop","UI/Shop/Shop_Tab_List.csb",32156,["router","gui"]],
	["crafting","UI/Production/Production_Tab_List.csb",8864,["router","gui"]],
	["titles","UI/Title/Title_All.csb",6132,["router","gui"]],
	["emblems","UI/Symbol/Symbol_Listview_Buff.csb",1432,["gui"]],
	["half_elixir","UI/Elixir/Elixir_Tab_StatInfo_Group_Elixir.csb",17616,["router","gui"]],
	["equipment_collections","UI/ItemBook/ItemBook_Tab_Collection.csb",80080,["router","gui"]],
	["pass","UI/Pass/Pass_All.csb",11280,["router","gui"]],
	["변신","UI/Change/Change_DetailView.csb",13180,["router","gui"]],
	["card_collections","UI/Change/Change_CollectionView.csb",23816,["router","gui"]],
	["map","UI/Map/Map_Tab_Area.csb",37560,["gui"]],
	["inventory","UI/FloatingUi/Inventory_All.csb",55712,["gui"]]]
var checks: int = 0
var failures: Array[String] = []
var measured: Dictionary = {}
var world: Node
var hud: Node
var ui: Node

func _initialize() -> void: run.call_deferred()

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		printerr("LIST_DRAG_DISTANCE_FAIL: " + label)
	return value

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func touch(at: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event,true)

func drag(at: Vector2, by: Vector2) -> void:
	for i: int in 6:
		var event := InputEventScreenDrag.new()
		event.relative = by/6.0
		event.position = at+by*float(i+1)/6.0
		root.push_input(event,true)
		await process_frame

func find(node: Node, scene: String, offset: int) -> Node2D:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	var meta: Dictionary = node.get_meta("original_ui_source",{})
	if str(meta.get("scene","")) == scene and int(meta.get("node_offset",-1)) == offset and node is Node2D: return node
	for child: Node in node.get_children():
		var found: Node2D = find(child,scene,offset)
		if found != null: return found
	return null

func content_of(node: Node2D) -> Node2D:
	return node.get_meta("source_scroll").content if node.has_meta("source_scroll") else node.get_meta("source_list_content")

func screen(node: Node2D) -> Vector2:
	return node.get_global_transform_with_canvas().origin

func route_at(at: Vector2) -> String:
	touch(at,true)
	var route: String = "router" if ui._native_buttons.is_capturing() else "gui"
	touch(at,false,true)
	return route

func points(node: Node2D) -> Array[Vector2]:
	var size: Array = node.get_meta("source_size")
	var place: Transform2D = node.get_node("SourceContentOrigin").get_global_transform_with_canvas()
	var result: Array[Vector2] = []
	for row: int in 9:
		for column: int in 7:
			var at: Vector2 = place*Vector2(float(size[0])*(column+0.5)/7.0,-float(size[1])*(row+0.5)/9.0)
			if root.get_visible_rect().has_point(at): result.append(at)
	return result

func measure(entry: Array) -> void:
	var node: Node2D = find(ui._coordinates,entry[1],entry[2])
	if not check(node != null,"the list is on the screen: "+str(entry)): return
	var content: Node2D = content_of(node)
	var found: Dictionary = {}
	await scan(entry,node,content,found)
	if entry[0] == "quests" and not found.has("gui"):
		# The rows fill this list from its top edge: the place beside them is
		# reached with the rows out of the way, as in a list with few quests.
		var rows: Array = content.get_children().filter(func(row: Node) -> bool: return row is CanvasItem and row.visible)
		for row: CanvasItem in rows: row.hide()
		await scan(entry,node,content,found)
		for row: Variant in rows:
			if is_instance_valid(row): row.show()
	measured[entry[0]] = found
	for route: String in entry[3]: check(found.has(route),"%s has a list drag by the %s route" % [entry[0],route])

func scan(entry: Array, node: Node2D, content: Node2D, found: Dictionary) -> void:
	var tries: Dictionary = {}
	for at: Vector2 in points(node):
		if found.size() == entry[3].size(): break
		var route: String = route_at(at)
		if found.has(route) or int(tries.get(route,0)) >= 3: continue
		tries[route] = int(tries.get(route,0))+1
		for by: Vector2 in [Vector2(0,-FINGER),Vector2(-FINGER,0)]:
			var before: Vector2 = screen(content)
			touch(at,true)
			await drag(at,by)
			var moved: Vector2 = screen(content)-before
			await drag(at+by,-by)
			var back: Vector2 = screen(content)-before
			touch(at,false,true)
			await frames()
			if moved.length() < 5.0: continue
			found[route] = moved
			check(moved.distance_to(by) < 1.0,"%s %s: the rows move %s for a finger drag of %s" % [entry[0],route,moved,by])
			check(back.length() < 1.0,"%s %s: and come back with the finger (%s)" % [entry[0],route,back])
			break

## Ends, wheel and the tap/drag threshold of the shared kit on the gui route.
func kit_limits() -> void:
	hud._navigate("titles")
	await frames(14)
	var node: Node2D = find(ui._coordinates,"UI/Title/Title_All.csb",6132)
	if not check(node != null,"the 작위 list is on the screen"): return
	var window: RefCounted = ui.feature_window("titles")
	var content: Node2D = content_of(node)
	var at := Vector2.INF
	for point: Vector2 in points(node):
		if route_at(point) == "gui":
			at = point
			break
	if not check(at.is_finite(),"a press beside the row buttons"): return
	var view: Dictionary = {}
	for key: String in window._scrolls:
		if window._scrolls[key].content == content: view = window._scrolls[key]
	for travel: Array in [[10.0,false],[16.0,true]]:
		touch(at,true)
		await drag(at,Vector2(0,-float(travel[0])))
		check(window._dragged() == travel[1],"%s px of finger %s a drag" % [travel[0],"is" if travel[1] else "is not"])
		touch(at,false,true)
	for end: Array in [[Vector2(0,3000),0.0],[Vector2(0,-9000),float(view.min)]]:
		touch(at,true)
		await drag(at,end[0])
		touch(at,false,true)
		check(is_equal_approx(content.position.y,end[1]),"the list stops at its end (%s)" % content.position.y)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = at
	root.push_input(wheel,true)
	await frames()
	check(is_equal_approx(content.position.y,minf(0.0,float(view.min)+120.0)),"a wheel step still moves the list 120 units")

func run() -> void:
	var ready: bool = PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	if ready: await _main()
	print("LIST_DRAG_DISTANCE_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"measured":str(measured)},ready,"finger drags on the original lists of actual Main")))
	quit(0 if failures.is_empty() else 1)

func _main() -> void:
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated profile"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	if not check(QA.enter_game(world),"Main enters"): return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	hud = world.hud
	await frames(20)
	ui = hud.original_main_ui_controller
	if not check(is_instance_valid(ui) and not is_equal_approx(ui._coordinates.scale.y,1.0),"the original UI is bound at a scale other than 1"): return
	# Display fixture: enough bag rows to scroll. Nothing here is saved.
	var stock: Dictionary = world.inventory.duplicate(true)
	for record: Dictionary in world.catalog_db["아이템"]:
		if stock.size() >= 160: break
		stock[str(record.name)] = 1
	for entry: Array in LISTS:
		hud._close_workspace()
		ui.close_feature_windows()
		await frames()
		match entry[0]:
			"inventory":
				world.inventory = stock
				hud.refresh_inventory(stock)
				hud.toggle_inventory()
			"map": hud.toggle_map()
			"card_collections": hud.open_normal_card_collections("변신")
			_: hud._navigate(entry[0])
		await frames(14)
		await measure(entry)
		if entry[0] == "map": ui.close_world_map()
	if hud.original_inventory_is_open(): ui.close_inventory()
	hud._close_workspace()
	await kit_limits()
	hud._close_workspace()
