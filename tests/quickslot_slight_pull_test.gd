extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## User list 2026-11-21 #26: "퀵슬롯 살짝 내리기 안 됨". AUTO used to be
## decided only on release after a 28 px vertical drag; the bottom-row slots
## leave little room and a finger sliding off the screen edge is canceled, so
## a slight pull did nothing. Real ScreenTouch/ScreenDrag on the actual Main:
## a quick pull of AUTO_PULL_DISTANCE switches AUTO while the finger moves
## (down: on / off again, up: off), a canceled touch keeps it, the original
## slot's AUTO icon follows, a tap still uses the slot and a held drag keeps
## the old release rules. Everything written under user:// is put back.
const QA = preload("res://tests/qa_class_selection.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_SLIGHT_PULL_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 6) -> void:
	for frame: int in range(count): await process_frame

func touch(at: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed; event.canceled = canceled
	root.push_input(event,true)

func drag(at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0; event.position = at; event.relative = relative
	root.push_input(event,true)

## Press, move by `delta` in `steps` frames, then release (or cancel).
func pull(from: Vector2, delta: Vector2, hold: float = 0.0, canceled: bool = false, steps: int = 4) -> void:
	touch(from,true)
	if hold > 0.0:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec()-start < hold*1000.0: await process_frame
	else: await process_frame
	for step: int in range(1,steps+1):
		drag(from+delta*float(step)/steps,delta/steps); await process_frame
	touch(from+delta,false,canceled)
	await frames(6)

## The game stalls right after the press; the moves and the release that waited
## come together in the next frame.
func stalled(from: Vector2, delta: Vector2, seconds: float) -> void:
	touch(from,true)
	await process_frame
	OS.delay_msec(int(seconds*1000.0))
	for step: int in range(1,5): drag(from+delta*float(step)/4,delta/4)
	touch(from+delta,false)
	await frames(6)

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

func registrable_item(world: Node) -> String:
	for key: String in world.inventory:
		if int(world.inventory[key]) > 0 and world._quickslot_registration_error("item",key).is_empty() and world._quickslot_auto_allowed({"kind":"item","id":key}): return key
	# No original pack (CI): the test fixture's healing potion
	# (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(world, ["potion"])
	for record: Variant in world.catalog_db.get("아이템",[]):
		if not record is Dictionary or int(record.get("heal",0)) <= 0: continue
		var key: String = str(record.get("name",""))
		if key.is_empty() or not world._quickslot_item_supported(key): continue
		world.inventory[key] = 5
		if world._quickslot_registration_error("item",key).is_empty() and world._quickslot_auto_allowed({"kind":"item","id":key}):
			world.hud.refresh_inventory(world.inventory)
			return key
		world.inventory.erase(key)
	return ""

func auto(world: Node, slot: int) -> bool:
	return bool((world.quickslots[slot] as Dictionary).get("auto",false))

## The original slot's AUTO icon, or null without the original quick slots.
func auto_icon(hud: Node, visible: int) -> Variant:
	var controller: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(controller) or controller.get("_quickslot_view") == null or not controller._quickslot_view.is_open(): return null
	var control: Control = hud.original_quickslot_control(visible)
	var node: Node = control
	while node != null and not (node is Node2D and str(node.get("source_member")).ends_with("Hud_QuickSlotSet.csb")): node = node.get_parent()
	if node == null: return null
	var icon: Variant = node.get("source_nodes").get(13684)
	return (icon as Node2D).is_visible_in_tree() if is_instance_valid(icon) else null

func finish(world: Node) -> void:
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print("QUICKSLOT_SLIGHT_PULL_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(1 if not failures.is_empty() else 0)

func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await frames(30)
	var hud: Node = world.hud
	check(L.AUTO_PULL_DISTANCE < L.AUTO_DISTANCE and L.AUTO_PULL_DISTANCE > L.TOUCH_SCROLL_DISTANCE, "a pull is shorter than the old release distance and longer than a tap's slop")
	var item: String = registrable_item(world)
	var visible: int = -1
	for index: int in range(10):
		if (world.quickslots[hud.quickslot_index(index)] as Dictionary).is_empty(): visible = index; break
	if not check(not item.is_empty() and visible >= 0, "a consumable and an empty quick slot"):
		await finish(world); return
	var slot: int = hud.quickslot_index(visible)
	hud.quickslot_assignment_requested.emit(slot,"item",item)
	await frames(6)
	check(str(world.quickslots[slot].get("id","")) == item, "the item is on the quick slot")
	var control: Control = hud.original_quickslot_control(visible)
	var point: Vector2 = control.get_global_transform_with_canvas()*(control.size*0.5)
	evidence["slot"] = {"item":item,"point":str(point),"room_below":root.get_visible_rect().size.y-point.y,"original":control != hud.v20_quickslot_buttons[visible]}
	# A quick horizontal movement used to page instead of dropping.
	var other: int = visible + (1 if visible%5 < 4 else -1)
	var target: int = hud.quickslot_index(other)
	var target_button: Control = hud.original_quickslot_control(other)
	var end: Vector2 = target_button.get_global_transform_with_canvas()*(target_button.size*0.5)
	var before: Array = world.quickslots.duplicate(true)
	var initial_pages: Array = world._quickslot_pages().duplicate()
	check(L.TOUCH_HOLD_SECONDS == 2.0,"pickup requires two seconds")
	var pressed: Array = []
	hud.quickslot_pressed.connect(func(index: int) -> void: pressed.append(index))
	await pull(point,end-point)
	check(world.quickslots == before and world._quickslot_pages() == initial_pages,"quick slide to adjacent slot cannot swap or page")
	touch(point,true)
	touch(end,false)
	check(world.quickslots == before, "coalesced quick slide cannot transfer")
	touch(point,true)
	hud.pointer_transfer.pressed_at = Time.get_ticks_msec() - 1900
	hud.pointer_transfer._process(0.0)
	check(not hud.pointer_transfer.preview.visible, "still no pickup at 1.9 s")
	drag(end,end-point)
	hud.pointer_transfer.pressed_at -= 300
	await frames(2)
	check(not hud.pointer_transfer.preview.visible, "an early slide cannot arm pickup later")
	touch(end,false)
	check(world.quickslots == before and pressed.is_empty(), "a paused slide cannot transfer, activate or toggle")
	touch(point,true)
	hud.pointer_transfer.pressed_at -= 2000
	touch(end,false)
	await frames(6)
	check(world.quickslots[target] == before[slot] and world.quickslots[slot] == before[target] and world._quickslot_pages() == initial_pages,"held coalesced release moves the slot without paging")
	await pull(end,point-end,L.TOUCH_HOLD_SECONDS+0.1)
	check(world.quickslots == before,"held touch transfers back")
	await pull(point,end-point,0.0,true)
	check(world.quickslots == before,"a canceled slot drag never commits")
	evidence["transfer"] = [visible,other,str(point),str(end)]
	var down := Vector2(2,L.AUTO_PULL_DISTANCE+2)
	await pull(point,down)
	check(auto(world,slot), "a slight pull down turns AUTO on")
	var icon: Variant = auto_icon(hud,visible)
	if icon != null: check(icon == true, "the original slot shows its AUTO icon")
	await pull(point,down)
	check(not auto(world,slot), "a slight pull down again turns it off")
	if icon != null: check(auto_icon(hud,visible) == false, "the AUTO icon goes away")
	await pull(point,down)
	await pull(point,Vector2(0,-(L.AUTO_PULL_DISTANCE+2)))
	check(not auto(world,slot), "a slight pull up turns AUTO off")
	# A tap still uses the slot.
	touch(point,true); await process_frame
	touch(point,false); await frames(6)
	evidence["tap"] = [str(pressed),slot,auto(world,slot),hud.pointer_transfer.pointer,hud.pointer_transfer.mode]
	check(pressed == [slot] and not auto(world,slot), "a tap uses the slot and does not switch AUTO")
	# A stalled frame between press and release (the release is only read at
	# the next frame) is not a hold: a one-frame tap still uses the slot.
	pressed.clear()
	touch(point,true)
	OS.delay_msec(int(L.DETAIL_HOLD_SECONDS*1000.0)+200)
	await process_frame
	touch(point,false); await frames(6)
	evidence["stalled_tap"] = [str(pressed),hud.pointer_transfer.pointer,hud.pointer_transfer.mode]
	check(pressed == [slot] and not auto(world,slot), "a tap across a stalled frame still uses the slot")
	# The moves of a quick pull wait behind the same stalled frame: still a pull.
	for stall: float in [L.DETAIL_HOLD_SECONDS+0.2, L.TOUCH_HOLD_SECONDS+0.2]:
		pressed.clear()
		await stalled(point,down,stall)
		check(auto(world,slot) and pressed.is_empty(), "a pull across a %.1f s stalled frame turns AUTO on" % stall)
		await stalled(point,Vector2(0,-(L.AUTO_PULL_DISTANCE+2)),stall)
		check(not auto(world,slot) and pressed.is_empty(), "and a pull up turns it off")
	# Neither a tap that wobbles nor a sideways slide becomes one.
	pressed.clear()
	await stalled(point,Vector2(1,L.TOUCH_SCROLL_DISTANCE-2),L.DETAIL_HOLD_SECONDS+0.2)
	check(pressed == [slot] and not auto(world,slot), "a wobbling tap across a stalled frame uses the slot only")
	pressed.clear()
	var slide_before: Array = world.quickslots.duplicate(true)
	await stalled(point,end-point,L.DETAIL_HOLD_SECONDS+0.2)
	check(pressed.is_empty() and world.quickslots == slide_before, "a sideways slide across a stalled frame changes nothing")
	# A finger that rested through running frames was holding the slot.
	pressed.clear()
	await pull(point,down,L.DETAIL_HOLD_SECONDS+0.2)
	check(pressed.is_empty() and not auto(world,slot), "a pull after a real hold does not switch AUTO")
	# Frames that keep running while the finger stays down still make a hold:
	# a stationary 0.3 s+ hold below pickup uses nothing.
	pressed.clear()
	var held_before: Array = world.quickslots.duplicate(true)
	touch(point,true)
	var held_from := Time.get_ticks_msec()
	while Time.get_ticks_msec()-held_from < int(L.DETAIL_HOLD_SECONDS*1000.0)+200: await process_frame
	await process_frame
	touch(point,false); await frames(6)
	check(pressed.is_empty() and world.quickslots == held_before, "a stationary hold below pickup still uses nothing")
	for canceled: bool in [false,true]:
		pressed.clear()
		touch(point,true)
		touch(point+down,false,canceled)
		await frames(3)
		check(auto(world,slot) and pressed.is_empty(), "coalesced down gesture switches AUTO without using an item (canceled=%s)" % canceled)
		await pull(point,Vector2(0,-(L.AUTO_PULL_DISTANCE+2)))
	# The finger slides off the bottom edge: the touch is canceled.
	await pull(point,down,0.0,true)
	check(auto(world,slot), "the switch survives a canceled touch at the screen edge")
	await pull(point,Vector2(0,-(L.AUTO_PULL_DISTANCE+2)))
	evidence["after_cancel"] = [hud.pointer_transfer.pointer,hud.pointer_transfer.mode]
	# A held drag keeps the release rules: a short held move changes nothing.
	await pull(point,down,L.TOUCH_HOLD_SECONDS+0.2)
	check(not auto(world,slot), "a held drag shorter than AUTO_DISTANCE does not switch AUTO")
	await pull(point,Vector2(0,L.AUTO_DISTANCE+20),L.TOUCH_HOLD_SECONDS+0.2)
	check(auto(world,slot), "a held drag past AUTO_DISTANCE still turns AUTO on at release")
	# Horizontal swipe still pages (left group, first slot).
	var pages: Array = world._quickslot_pages().duplicate()
	var left: Control = hud.original_quickslot_control(0)
	point = left.get_global_transform_with_canvas()*(left.size*0.5)
	await pull(point,Vector2(-(L.QUICK_PAGE_SWIPE_DISTANCE+40),0),0.0,false,5)
	evidence["pages"] = [str(pages),str(world._quickslot_pages())]
	check(world._quickslot_pages() != pages, "a horizontal swipe still changes the page")
	await finish(world)
