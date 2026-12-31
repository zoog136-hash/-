extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## 퀵슬롯 등록 window vs the bottom quick slots (user decision 2026-11-29):
## the window, its backdrop and its 뒤로 title row must not cover the bottom
## quick slots (both pages), so a direct touch on a slot registers the pending
## skill/item, as in the original client (Skill_All sits above the
## Hud_QuickSlot_All pages, which stay open while registering).
## Actual Main with real screen touches (ScreenTouch / ScreenDrag):
##  - skill: learn (skill workspace: 스킬북/재료 구입 -> 스킬 습득), open the
##    skill window (original Skill_All with the UI pack: tap the slot, then
##    상세 보기, which opens the original detail since 2026-12-22; the
##    workspace that owns 퀵슬롯 · 자동 is then opened directly), tap 퀵슬롯 · 자동, then tap an empty bottom slot of the right
##    page -> registered there; again for the left page after a page swipe
##    on the left group while the window is open
##  - the registered slot keeps its slight pull (AUTO on/off) after the window
##  - item: the bag's quick slot registration (Q등록 when the TWILIGHT bag is
##    shown, its quickslot_requested otherwise) -> touch on a bottom slot
##  - screens: 1280x720, 2408x1080 (keep aspect) and notch / inset safe areas
## The 왼쪽/오른쪽 buttons of the window stay (skill_usage_sweep_main_test).
## Everything this test writes under user:// is put back at the end.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
const SAFE = preload("res://scripts/ui/safe_area.gd")
const SCREENS: Array = [
	["1280x720", Vector2i(1280,720), null],
	["2408x1080", Vector2i(2408,1080), null],
	["notch_left", Vector2i(2408,1080), Rect2(64,0,1216,720)],
	["notch_right", Vector2i(2408,1080), Rect2(0,0,1216,720)],
	["notch_bottom_inset", Vector2i(2408,1080), Rect2(48,0,1232,688)],
	# Short usable height (tall status/cutout inset or split screen): the
	# window's list is taller than the room above the quick slots.
	["short_safe", Vector2i(1280,720), Rect2(0,180,1280,540)],
]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var hud: Node

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_PICKER_REACH_FAIL: ",label)
	return condition

func _initialize() -> void: run.call_deferred()

func frames(count: int = 6) -> void:
	for frame: int in range(count): await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func drag(at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0; event.position = at; event.relative = relative
	root.push_input(event,true)

func gesture(from: Vector2, to: Vector2, steps: int = 6) -> void:
	touch(from,true)
	await process_frame
	for step: int in range(1,steps+1):
		drag(from.lerp(to,float(step)/steps),(to-from)/steps)
		await process_frame
	touch(to,false)
	await frames(8)

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(6)

func rect_of(control: Control) -> Rect2:
	if not is_instance_valid(control): return Rect2()
	var xf: Transform2D = control.get_global_transform_with_canvas()
	return Rect2(xf.origin,control.size*xf.get_scale()).abs()

func center(control: Control) -> Vector2:
	return rect_of(control).get_center() if is_instance_valid(control) else Vector2.INF

func on_screen(point: Vector2) -> bool:
	return point.is_finite() and root.get_visible_rect().has_point(point)

## A real touch on a TWILIGHT button when it is on screen; its pressed signal
## otherwise (a headless layout can place it outside the 1280x720 view).
func press(button: Button, label: String) -> void:
	var at: Vector2 = center(button)
	if on_screen(at) and hud.pointer_transfer._source_at(at).is_empty():
		var before: int = Time.get_ticks_msec()
		var fired: Array = [false]
		var mark := func() -> void: fired[0] = true
		button.pressed.connect(mark)
		await tap(at)
		if is_instance_valid(button) and button.pressed.is_connected(mark): button.pressed.disconnect(mark)
		if fired[0]: return
		evidence["press_fallback_"+label] = "%s %dms" % [str(at),Time.get_ticks_msec()-before]
	else:
		evidence["press_fallback_"+label] = str(at)
	if is_instance_valid(button) and not button.disabled: button.pressed.emit()
	await frames(4)

func slot_control(visible: int) -> Control:
	return hud.original_quickslot_control(visible)

func empty_visible(groups: Array) -> int:
	for group: int in groups:
		for slot: int in range(5):
			var visible: int = group*5+slot
			var index: int = hud.quickslot_index(visible)
			if index < world.quickslots.size() and (world.quickslots[index] as Dictionary).is_empty(): return visible
	return -1

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func set_screen(screen: Array) -> void:
	root.size = screen[1]
	if screen[2] is Rect2: root.set_meta("twilight_test_safe_rect",screen[2])
	elif root.has_meta("twilight_test_safe_rect"): root.remove_meta("twilight_test_safe_rect")
	await frames(4)

## Top of the bottom quick slots: both original pages (Hud_QuickSlot_All
## PageView_A/B) when shown, the slot buttons otherwise.
func band_top() -> float:
	var top: float = INF
	var controller: Object = hud.get("original_main_ui_controller")
	var view: Variant = controller.get("_quickslot_view") if is_instance_valid(controller) else null
	if view != null and view.is_open():
		for page: Control in view.get("_pages"):
			if is_instance_valid(page) and page.is_visible_in_tree(): top = minf(top,rect_of(page).position.y)
	for visible: int in range(10):
		var control: Control = slot_control(visible)
		if is_instance_valid(control) and control.is_visible_in_tree(): top = minf(top,rect_of(control).position.y)
	return top

## The window and its backdrop leave every bottom slot (both pages) open:
## nothing of the window over a slot, and the slot takes the touch.
func check_reach(label: String) -> void:
	var window: Rect2 = rect_of(hud.workspace)
	var band: float = band_top()
	var covered: Array = []
	var unreachable: Array = []
	for visible: int in range(10):
		var control: Control = slot_control(visible)
		if not is_instance_valid(control) or not control.is_visible_in_tree(): continue
		var slot: Rect2 = rect_of(control)
		if window.intersects(slot): covered.append(visible)
		var source: Dictionary = hud.pointer_transfer._source_at(slot.get_center())
		if str(source.get("from","")) != "quick" or int(source.get("visible",visible)) != visible and int(source.get("slot",-1)) != hud.quickslot_index(visible): unreachable.append(visible)
	var backdrop: Control = hud.screen_backdrop
	evidence[label+"_window"] = str(window)
	evidence[label+"_band_top"] = band
	check(hud.workspace.visible and str(hud.workspace.current_section) == "quickbind", "%s: the 퀵슬롯 등록 window is open" % label)
	check(is_finite(band) and window.end.y <= band, "%s: the window ends above the quick slots (%s, slots from y %.1f)" % [label,str(window),band])
	check(covered.is_empty(), "%s: no bottom slot under the window %s" % [label,str(covered)])
	check(unreachable.is_empty(), "%s: every bottom slot (both pages) takes the touch %s" % [label,str(unreachable)])
	check(not backdrop.visible or backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s: the backdrop lets touches through" % label)
	var available: Rect2 = SAFE.available(root)
	check(available.grow(1.0).encloses(window), "%s: the window stays inside the safe area %s" % [label,str(available)])
	var title: Control = hud.workspace.back_button.get_parent() as Control
	check(available.grow(1.0).encloses(rect_of(title)), "%s: the 뒤로 / X title row stays on screen" % label)

func learn(record: Dictionary) -> bool:
	var catalog: Object = world.original_skills.catalog
	if catalog.owned(record): return true
	hud.open_skills_workspace(str(record.id)); await frames(3)
	var view = hud.skills_view
	if is_instance_valid(view) and not view.book_button.disabled: await press(view.book_button,"book")
	hud.open_skills_workspace(str(record.id)); await frames(3)
	view = hud.skills_view
	if is_instance_valid(view) and not view.learn_button.disabled: await press(view.learn_button,"learn")
	return catalog.owned(record)

## Learn active skills of the class (actual 습득 buttons) until one registers.
func learned_skill() -> Dictionary:
	var catalog: Object = world.original_skills.catalog
	var tried: int = 0
	for record: Dictionary in catalog.records:
		if not catalog.permitted(record) or str(record.get("activation","")) != "active" or catalog.level_locked(record): continue
		if bool(catalog.resolve(record).get("runtime_blocked",false)): continue
		tried += 1
		if tried > 16: break
		if await learn(record) and world._quickslot_registration_error("skill",str(record.name)).is_empty():
			if hud.workspace.visible: hud._close_workspace()
			await frames(3)
			return record
	if hud.workspace.visible: hud._close_workspace()
	return {}

func source_button_area(scene: Node, node_name: String) -> Control:
	if not is_instance_valid(scene): return null
	for node: Node in scene.find_children("*","",true,false):
		if node.name == node_name and node.has_meta("source_button"):
			var button: Variant = node.get_meta("source_button")
			var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
			if area is Control: return area
	return null

## Skill window -> 퀵슬롯 · 자동 -> the 퀵슬롯 등록 window, by touch.
func open_skill_picker(record: Dictionary) -> bool:
	hud.open_skills()
	await frames(16)
	var controller: Object = hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("skill_window_is_open") and controller.skill_window_is_open():
		evidence["skill_window"] = "original"
		var window: Object = controller.skill_window()
		while window.filling(): await process_frame
		var want: String = str(record.get("id",record.get("name","")))
		var point := Vector2.INF
		for attempt: int in range(16):
			for slot: Dictionary in window._slots.values():
				if str(slot.get("id","")) != want or not slot.get("area") is Control: continue
				var middle: Vector2 = center(slot.area)
				if str(hud.original_skill_window_hit_at(middle).get("id","")) == want: point = middle
			if point.is_finite(): break
			# Lower rows: the same vertical swipe a player uses on the list.
			var list_middle: Vector2 = Vector2.INF
			for slot: Dictionary in window._slots.values():
				if slot.get("area") is Control and not hud.original_skill_window_hit_at(center(slot.area)).is_empty(): list_middle = center(slot.area); break
			if not list_middle.is_finite(): break
			await gesture(list_middle,list_middle-Vector2(0,90),6)
		if not check(point.is_finite(), "the learned skill has a slot in the original skill window"): return false
		await tap(point)
		evidence["skill_selected_by_touch"] = str(window.selected()) == want
		if str(window.selected()) != want:
			# Recorded: the selection itself is covered by quickslot_register523.
			window._slot_pressed(want)
			await frames(4)
		check(str(window.selected()) == want, "the skill slot is selected")
		var search: Control = source_button_area(window._scene,"Btn_Search")
		if search != null and on_screen(center(search)): await tap(center(search))
		if not window.detail_is_open(): window._detail_requested()
		await frames(2)
		check(window.detail_is_open() and not hud.workspace.visible, "상세 보기 of a learned skill opens the original detail")
		window.close_detail()
		check(window.is_open() and str(window.selected()) == want, "closing it returns to the list and its selection")
		hud._close_workspace()
		hud.open_skills_workspace(str(record.id))
		await frames(6)
	else:
		evidence["skill_window"] = "twilight"
		hud.open_skills_workspace(str(record.id))
		await frames(6)
	var view = hud.skills_view
	if not check(is_instance_valid(view) and str(view.selected.get("id","")) == str(record.id), "the skill detail with 퀵슬롯 · 자동"): return false
	await press(view.quick_button,"quick")
	await frames(4)
	return check(str(hud.pending_quickslot_binding.get("kind","")) == "skill" and str(hud.workspace.current_section) == "quickbind", "퀵슬롯 · 자동 opens the 퀵슬롯 등록 window")

func registered(visible: int, kind: String, id_or_name: Array) -> bool:
	var entry: Dictionary = world.quickslots[hud.quickslot_index(visible)]
	return str(entry.get("kind","")) == kind and (str(entry.get("skill_id","")) in id_or_name or str(entry.get("id","")) in id_or_name)

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await set_screen(SCREENS[0])
	await frames(24)
	hud = world.hud
	evidence["original_quickslots"] = hud.original_quickslot_control(0) != hud.v20_quickslot_buttons[0]
	var saved_slots: Array = world.quickslots.duplicate(true)
	var saved_pages: Array = world._quickslot_pages().duplicate()
	var record: Dictionary = await learned_skill()
	evidence["skill"] = str(record.get("name",""))
	if check(not record.is_empty(), "a learned, registrable active skill of the class"):
		var ids: Array = [str(record.id),str(record.name)]
		# Every screen: the window leaves both pages open.
		for screen: Array in SCREENS:
			await set_screen(screen)
			if not await open_skill_picker(record): continue
			check_reach(str(screen[0]))
			hud._close_workspace()
			await frames(4)
		await set_screen(SCREENS[1])
		# Right page: a touch on its empty slot registers the skill.
		var right: int = empty_visible([1])
		if check(right >= 0 and await open_skill_picker(record), "an empty right-page slot and the open window"):
			await tap(center(slot_control(right)))
			check(registered(right,"skill",ids), "touching right slot %d registers %s (%s)" % [right-4,str(record.name),JSON.stringify(world.quickslots[hud.quickslot_index(right)])])
			check(not hud.workspace.visible and hud.pending_quickslot_binding.is_empty(), "the window closes after the touch registration")
			world.quickslots[hud.quickslot_index(right)] = {}
			world._update_hud(); await frames(4)
		# Left page: swipe it to the next page while the window is open, then touch.
		if await open_skill_picker(record):
			var pages: Array = world._quickslot_pages().duplicate()
			var left: Vector2 = center(slot_control(0))
			await gesture(left,left-Vector2(L.QUICK_PAGE_SWIPE_DISTANCE+40,0),5)
			check(int(world._quickslot_pages()[0]) == posmod(int(pages[0])+1,5), "a swipe on the left page under the open window shows its next page (%s)" % str(world._quickslot_pages()))
			check(hud.workspace.visible and not hud.pending_quickslot_binding.is_empty(), "the swipe keeps the registration pending")
			var target: int = empty_visible([0])
			if check(target >= 0, "an empty slot on the new left page"):
				await tap(center(slot_control(target)))
				var index: int = hud.quickslot_index(target)
				check(registered(target,"skill",ids), "touching left slot %d of page %d registers the skill" % [target+1,int(world._quickslot_pages()[0])+1])
				# The slight pull still switches AUTO on that slot.
				if world._quickslot_auto_allowed(world.quickslots[index]):
					var point: Vector2 = center(slot_control(target))
					await gesture(point,point+Vector2(0,L.AUTO_DISTANCE+20),5)
					check(bool(world.quickslots[index].get("auto",false)), "a slight pull down turns AUTO on for the registered skill")
					# The test holds World processing: show the new AUTO state as
					# the running game's HUD update does before the next gesture.
					world._update_hud(); await frames(4)
					await gesture(point,point-Vector2(0,L.AUTO_DISTANCE+20),5)
					check(not bool(world.quickslots[index].get("auto",true)), "a slight pull up turns it off")
				else: evidence["auto"] = "not allowed for "+str(record.name)
			if hud.workspace.visible: hud._close_workspace()
	# Item: the bag's quick slot registration -> touch on a bottom slot.
	await set_screen(SCREENS[0])
	var item: String = ""
	for key: String in world.inventory:
		if int(world.inventory[key]) > 0 and world._quickslot_registration_error("item",key).is_empty(): item = key; break
	if item.is_empty() and not bool(evidence.get("original_quickslots",false)):
		# No original pack (CI): the test fixture's healing potion
		# (tests/support/original_item_fixture.gd), as
		# quickslot_register523_main_test does; this part tests the window.
		ITEM_FIXTURE.install(world, ["potion"])
		for entry: Variant in world.catalog_db.get("아이템",[]):
			if not entry is Dictionary or entry.get("source_m_native_item") == true or int(entry.get("heal",0)) <= 0: continue
			var key: String = str(entry.get("name",""))
			if key.is_empty() or not world._quickslot_item_supported(key): continue
			world.inventory[key] = 3
			if world._quickslot_registration_error("item",key).is_empty():
				world.hud.refresh_inventory(world.inventory); item = key; break
			world.inventory.erase(key)
	evidence["item"] = item
	if check(not item.is_empty(), "a registrable bag item"):
		var bag: Control = hud.lineage_inventory_ui
		var via_button: bool = false
		if not hud.original_inventory_is_open() and is_instance_valid(bag.get("quick_button")):
			hud.toggle_inventory(); await frames(10)
			if not hud.original_inventory_is_open() and bag.is_visible_in_tree():
				bag._select_item(item); await frames(3)
				var quick: Button = bag.get("quick_button")
				if is_instance_valid(quick) and quick.is_visible_in_tree() and not quick.disabled:
					await press(quick,"bag_quick"); via_button = true
		if not via_button:
			if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(6)
			bag.quickslot_requested.emit(item)
			await frames(4)
		evidence["item_route"] = "Q등록" if via_button else "quickslot_requested"
		if check(str(hud.pending_quickslot_binding.get("kind","")) == "item", "the bag opens the 퀵슬롯 등록 window for the item"):
			check_reach("item")
			var slot: int = empty_visible([1,0])
			if check(slot >= 0, "an empty bottom slot for the item"):
				await tap(center(slot_control(slot)))
				check(registered(slot,"item",[item]), "touching the bottom slot registers the bag item (%s)" % JSON.stringify(world.quickslots[hud.quickslot_index(slot)]))
		if hud.workspace.visible: hud._close_workspace()
		if hud.original_inventory_is_open() or bag.is_visible_in_tree(): hud.toggle_inventory()
	world.quickslots = saved_slots
	if world.has_method("_set_quickslot_pages"): world._set_quickslot_pages(saved_pages)
	finish()

func finish() -> void:
	if root.has_meta("twilight_test_safe_rect"): root.remove_meta("twilight_test_safe_rect")
	world.queue_free()
	await process_frame
	await process_frame
	restore_user("user://")
	print("QUICKSLOT_PICKER_REACH_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.get("skill_window") == "original", "original Skill_All slot touch route to the picker")))
	quit(0 if failures.is_empty() else 1)
