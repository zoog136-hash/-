extends "res://tests/quickslot_register523_main_test.gd"
## A long press on a slot of the original skill window and a drag to a quick
## slot is the player's only way to register a skill there. This plays that
## gesture on actual Main at the phone's 2000x897 with real ScreenTouch /
## ScreenDrag events under bad conditions: finger jitter in the hold, frame
## hitches (the main thread is really blocked, and the moves made meanwhile
## arrive together after it), hold times around the limit, second fingers,
## canceled touches, a scrolled list and HUD refreshes in mid-drag. Every case
## also asserts what must hold however it ends: no cast, no other slot changed,
## no detail opened, the list not scrolled by a carry, nothing left captured.
##  - source_skill_scroll_drag_main_test covers list swipes, unlearned skills,
##    mouse and reload; quickslot_register523_main_test the plain hold and drag.
##  - The other side of the same rule: a list swipe, however slow, late,
##    interrupted or stalled, scrolls and never carries a skill (_swipes).
##  - "observed" in the marker records ambiguous outcomes. They are not
##    expectations: only the safety rules above are asserted for them.
## Needs the original pack; without it only the fallback workspace is checked.
const HITCHES: Array[int] = [150,400,900]
const HOLD_MS: int = 420 # comfortably over L.DETAIL_HOLD_SECONDS
const LEFT: int = 2 # an empty quick slot left of the window: mostly sideways
const BELOW: int = 7 # an empty quick slot below the window: mostly downwards
const TAKEN_LEFT: int = 1
const TAKEN_BELOW: int = 8

var world: Node
var hud: Node
var window: Object
var pointer: Node
var skill: String = ""
var other: String = ""
var tile: Vector2
var casts: Array = []
var assigned: Array = []
var observed: Dictionary = {}
var before: Dictionary = {}
var registered_cases: int = 0

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("SKILL_DRAG_HITCH_FAIL: ",label)
	return condition

func finger(at: Vector2, down: bool, index: int = 0, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index; event.position = at; event.pressed = down; event.canceled = canceled
	root.push_input(event,true)

func slide(at: Vector2, from: Vector2, index: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index; event.position = at; event.relative = at-from
	root.push_input(event,true)

func path(from: Vector2, to: Vector2, steps: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for step: int in range(1,steps+1): out.append(from.lerp(to,float(step)/steps))
	return out

## One move per frame, or all of them in one go (`batch`).
func moves(from: Vector2, points: Array[Vector2], batch: bool = false) -> void:
	var last: Vector2 = from
	for at: Vector2 in points:
		slide(at,last)
		last = at
		if not batch: await process_frame

func wait_ms(ms: int) -> void:
	var start: int = Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < ms: await process_frame

func entry_id(entry: Dictionary) -> String:
	return "" if entry.is_empty() else "%s:%s:%s" % [entry.get("kind",""),entry.get("skill_id",entry.get("id","")),entry.get("auto",false)]

func slot_ids() -> Array:
	return world.quickslots.map(func(entry: Dictionary) -> String: return entry_id(entry))

func at_slot(visible: int) -> Vector2:
	return center(slot_control(hud,visible))

## The same two occupied slots and eight empty ones before every case.
func start_case() -> void:
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.ui_preferences.edited_quickslots[world.job_class] = true
	for visible: int in [TAKEN_LEFT,TAKEN_BELOW]: world._on_quickslot_assignment_requested(hud.quickslot_index(visible),"skill",other)
	world._publish_player_hud(false)
	await frames(2)
	casts.clear(); assigned.clear()
	before = {"slots":slot_ids(),"mp":world.mp,"cooldowns":world.skill_cooldowns.keys(),"scroll":window._scroll,"selected":window.selected()}

## Ends a case. `target` is the visible slot the skill must be in, -1 when
## nothing may change, -2 for an observation (`allowed` is where it may land).
func end_case(label: String, target: int, allowed: int = -1, scroll_free: bool = false) -> bool:
	await frames(3)
	var expected: Array = before.slots.duplicate()
	var wanted: String = "skill:%s:false" % skill
	var landed: int = target if target != -2 else allowed
	var now: Array = slot_ids()
	var hit: bool = landed >= 0 and now[hud.quickslot_index(landed)] == wanted
	if target >= 0 or (target == -2 and hit): expected[hud.quickslot_index(landed)] = wanted
	if target >= 0:
		if check(hit,label+": the exact skill is registered, not "+str(now[hud.quickslot_index(target)])): registered_cases += 1
	elif target == -2: observed[label] = "registered" if hit else "not registered"
	check(now == expected,label+": no other slot changed")
	check(assigned.size() == (1 if hit and target != -1 else 0),label+": registered at most once "+str(assigned))
	check(casts.is_empty() and world.mp >= before.mp and world.pending_attack.is_empty() and world.skill_cooldowns.keys().all(func(key: Variant) -> bool: return key in before.cooldowns),label+": no skill was cast "+str(casts))
	check(not window.detail_is_open() and not hud.workspace.visible and window.selected() == before.selected,label+": no detail opened and nothing was selected")
	check(scroll_free or window._scroll == before.scroll,label+": the list did not scroll")
	idle(label)
	return hit

func idle(label: String) -> void:
	var tinted: bool = false
	for visible: int in 10: tinted = tinted or slot_control(hud,visible).modulate != Color.WHITE
	check(pointer.pointer == -2 and pointer.source.is_empty() and pointer.mode.is_empty() and not pointer.preview.visible and not pointer.hint.visible and not pointer.remove_target.visible and not tinted,label+": nothing stays captured or drawn")
	check(window.is_open() and window._scene.visible,label+": the skill window is still open")

## After a failed drag: the list still selects by a tap, scrolls by a swipe
## and registers by a normal hold and drag.
func usable(label: String) -> void:
	await start_case()
	finger(tile,true); finger(tile,false)
	await frames(2)
	check(window.selected() == skill and slot_ids() == before.slots and casts.is_empty(),label+": afterwards a tap still selects")
	var scroll: float = window._scroll
	var step: float = -40.0 if scroll > window._scroll_min+100.0 else 40.0
	finger(tile,true)
	await moves(tile,path(tile,tile+Vector2(0,step),1),true)
	finger(tile+Vector2(0,step),false)
	check(window._scroll != scroll,label+": afterwards a swipe still scrolls")
	window._move_scroll(scroll-window._scroll)
	await start_case()
	await carry(at_slot(BELOW))
	await end_case(label+", then a normal drag",BELOW)

## A normal hold: past the limit and at least one whole frame after it, so a
## slow renderer does not turn it into one of the hitch cases below.
func rest() -> void:
	await wait_ms(HOLD_MS)
	await frames(2)

func hold() -> void:
	finger(tile,true)
	await rest()

func carry(to: Vector2) -> void:
	await hold()
	await moves(tile,path(tile,to,8))
	finger(to,false)

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	var original: bool = false
	if check(QA.enter_game(world,"기사"),"actual Main entry"):
		world._clear_monsters()
		await frames(30)
		hud = world.hud
		pointer = hud.pointer_transfer
		hud.quickslot_pressed.connect(func(index: int) -> void: casts.append(index))
		hud.quickslot_assignment_requested.connect(func(index: int, kind: String, id: String) -> void: assigned.append([index,kind,id]))
		hud.open_skills()
		await frames(10)
		original = hud.original_skill_window_is_open()
		if original: await original_window()
		elif is_instance_valid(hud.original_main_ui_controller) and hud.original_main_ui_controller.get("_pack") != null: check(false,"the original skill window opens with the UI pack")
		else: check(is_instance_valid(hud.skills_view) and hud.workspace.visible,"without the pack the workspace is the fallback")
	evidence["observed"] = observed
	evidence["registered_cases"] = registered_cases
	print("SKILL_DRAG_HITCH_RESULT "+JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},original,"long-press drags of the original skill window")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

## Registrable skills with a fully shown slot; one that is not learned yet is
## learned for the fixture.
func pick(exclude: String) -> Dictionary:
	var catalog: Object = world.original_skills.catalog
	for slot: Dictionary in window._slots.values():
		var id: String = str(slot.id)
		var at: Vector2 = center(slot.get("area"))
		var record: Dictionary = catalog.record_for(id)
		if id == exclude or str(record.get("activation","")) != "active" or not catalog.permitted(record): continue
		if [Vector2(0,30),Vector2(0,-30),Vector2.ZERO].any(func(off: Vector2) -> bool: return str(hud.original_skill_window_hit_at(at+off).get("id","")) != id): continue
		if not world._quickslot_registration_error("skill",id).is_empty():
			var had: bool = catalog.learned.has(id)
			catalog.learned[id] = 1
			if not world._quickslot_registration_error("skill",id).is_empty():
				if not had: catalog.learned.erase(id)
				continue
		return {"id":id,"at":at,"name":record.get("name","")}
	return {}

func original_window() -> void:
	window = hud.original_main_ui_controller.skill_window()
	while window.filling(): await process_frame
	var first: Dictionary = pick("")
	var second: Dictionary = pick(str(first.get("id","")))
	if not check(not first.is_empty() and not second.is_empty(),"two registrable skills in the first rows"): return
	skill = first.id; tile = first.at; other = second.id
	evidence["skill"] = [first.name,str(tile),str(at_slot(LEFT)),str(at_slot(BELOW))]
	await _plain()
	await _jitter()
	await _swipes()
	await _in_place()
	await _hitches()
	await _hold_limit()
	await _targets()
	await _fingers()
	await _refreshes()
	await _scrolled()
	await _sizes()

## (a) and (e): every quick slot in reach, with a hold; sideways without one.
func _plain() -> void:
	for visible: int in [0,LEFT,4,5,BELOW,9]:
		await start_case()
		await carry(at_slot(visible))
		await end_case("hold and drag to slot %d" % visible,visible)
	for visible: int in [LEFT,BELOW]:
		await start_case()
		var aside: Vector2 = tile-Vector2(70,0)
		finger(tile,true)
		await moves(tile,path(tile,aside,7))
		await moves(aside,path(aside,at_slot(visible),6))
		finger(at_slot(visible),false)
		await end_case("sideways without a hold to slot %d" % visible,visible)

## (b) A finger is never still. Anywhere within the original move threshold of
## 10 (at most the scroll distance) around the touch-down point the hold counts, wherever it settles.
func _jitter() -> void:
	check(pointer.SKILL_HOLD_MOVE_PX == 10.0 and L.TOUCH_SCROLL_DISTANCE == 10.0,"a hold ends exactly where a scroll begins")
	for radius: int in [1,2,3,4,5,6,9]:
		for visible: int in [LEFT,BELOW]:
			await start_case()
			finger(tile,true)
			var last: Vector2 = tile
			var start: int = Time.get_ticks_msec()
			var turn: int = 0
			while Time.get_ticks_msec()-start < HOLD_MS or turn%4 != 0:
				var at: Vector2 = tile+[Vector2(radius,0),Vector2(0,radius),Vector2(-1,1),Vector2(0,-radius)][turn%4]
				slide(at,last); last = at; turn += 1
				await process_frame
			await frames(2)
			await moves(last,path(last,at_slot(visible),8))
			finger(at_slot(visible),false)
			await end_case("jitter of %d px to slot %d" % [radius,visible],visible)
			# The finger settles `radius` below the touch-down point, then a
			# slow start: 3 px per event at first, as a real finger.
			await start_case()
			await settled_carry(radius,visible)
			await end_case("settled %d px off to slot %d" % [radius,visible],visible)
	# Settled for a while, then a hitch covers the rest of the hold and the
	# first small moves: the frames before it have seen the finger at rest.
	for visible: int in [LEFT,BELOW]:
		await start_case()
		finger(tile,true)
		var settled: Vector2 = tile+Vector2(0,6)
		slide(settled,tile)
		while pointer._observed_held_ms() < 160: await process_frame
		OS.delay_msec(400)
		await moves(settled,path(settled,at_slot(visible),150),true)
		finger(at_slot(visible),false)
		await end_case("settled 6 px off, then a 400 ms hitch, to slot %d" % visible,visible)

func settled_carry(radius: int, visible: int) -> void:
	finger(tile,true)
	var settled: Vector2 = tile+Vector2(0,radius)
	slide(settled,tile)
	await rest()
	var toward: Vector2 = settled+(at_slot(visible)-settled).normalized()*30.0
	await moves(settled,path(settled,toward,10))
	await moves(toward,path(toward,at_slot(visible),6))
	finger(at_slot(visible),false)

## The finger travels `delta` at `speed` px/s in real time, with a sideways
## wobble as a real finger has.
func travel(from: Vector2, delta: Vector2, speed: float) -> Vector2:
	var start: int = Time.get_ticks_msec()
	var last: Vector2 = from
	var turn: int = 0
	while last.distance_to(from) < delta.length():
		await process_frame
		turn += 1
		var done: float = minf(1.0,speed*(Time.get_ticks_msec()-start)/1000.0/delta.length())
		var at: Vector2 = from+delta*done
		if done < 1.0: at.x += 0.6*(turn%3-1)
		if at == last: continue
		slide(at,last); last = at
		carried = carried or pointer.mode == "drag" or pointer.preview.visible
	return last

var carried: bool = false

## Every swipe goes on to the empty quick slot below the window and ends
## there: a skill that was picked up by mistake would be registered.
func end_swipe(label: String, from: Vector2) -> void:
	check(pointer.mode == "scroll" and not carried,label+": the list owns the finger")
	check(window._scroll != before.scroll,label+": the list scrolled")
	await moves(from,path(from,at_slot(BELOW),6))
	check(pointer.mode == "scroll",label+": still the list's over the quick slot")
	finger(at_slot(BELOW),false)
	await end_case(label+", swiped on to a quick slot",-1,-1,true)
	window._move_scroll(before.scroll-window._scroll)

func start_swipe() -> void:
	await start_case()
	carried = false
	finger(tile,true)

func _swipes() -> void:
	var up := Vector2(0,-30)
	for speed: float in [20.0,30.0,45.0,90.0,400.0]:
		await start_swipe()
		await end_swipe("a swipe at %d px/s" % speed,await travel(tile,up,speed))
	for wait: int in [100,200]:
		for speed: float in [45.0,90.0,400.0]:
			var label: String = "a %d ms rest, then a swipe at %d px/s" % [wait,speed]
			await start_swipe()
			await wait_ms(wait)
			# A slow renderer can turn the short rest into a real hold; the
			# first step is made at once, before it can add another frame.
			if Time.get_ticks_msec()-int(pointer.pressed_at) > 260:
				observed[label] = "not measurable: frames too slow"
				finger(tile,false); await frames(2)
				continue
			slide(tile+Vector2(0,-2),tile)
			await end_swipe(label,await travel(tile+Vector2(0,-2),up,speed))
	# A finger that leaves just before 0.30 s at 30 frames per second: its first
	# move arrives after 0.30 s, already past the threshold. The frame it took to
	# arrive is no part of the hold.
	for wait: int in [262,274,286]:
		await start_swipe()
		await wait_ms(wait-33)
		await process_frame
		while Time.get_ticks_msec()-int(pointer.pressed_at) < wait: OS.delay_msec(1)
		if Time.get_ticks_msec()-int(pointer.pressed_at) > 295:
			observed["left at %d ms" % wait] = "not measurable: frames too slow"
			finger(tile,false); await frames(2)
			continue
		OS.delay_msec(310-(Time.get_ticks_msec()-int(pointer.pressed_at)))
		slide(tile+Vector2(0,-14),tile)
		await process_frame
		await end_swipe("a finger that left at %d ms" % wait,await travel(tile+Vector2(0,-14),up,300.0))
	# The same swipe at 8 frames per second.
	await start_swipe()
	var slow: Vector2 = tile
	for step: int in 8:
		OS.delay_msec(120)
		slide(slow+Vector2(0,-3),slow)
		slow.y -= 3.0
		await process_frame
	await end_swipe("a swipe at 25 px/s, 120 ms a frame",slow)
	for distance: int in [12,20]:
		await start_swipe()
		var middle: Vector2 = await travel(tile,Vector2(0,-distance),90.0)
		await wait_ms(600)
		await end_swipe("a swipe with a 600 ms pause after %d px" % distance,await travel(middle,up,60.0))
	# Slow, still inside the threshold when the hold time passes or a hitch
	# stops the frames: the moves made in the hitch arrive one by one or as one.
	for steps: int in [1,20]:
		await start_swipe()
		var near: Vector2 = await travel(tile,Vector2(0,-7),60.0)
		OS.delay_msec(400)
		await moves(near,path(near,near+Vector2(0,-60),steps),true)
		await end_swipe("a swipe with a 400 ms hitch after 7 px, %d moves" % steps,near+Vector2(0,-60))
	# A flick: all of it between two frames, let go in the list.
	await start_case()
	finger(tile,true)
	await moves(tile,path(tile,tile+Vector2(0,-60),3),true)
	finger(tile+Vector2(0,-60),false)
	await frames(2)
	check(window._scroll != before.scroll and window.selected() == before.selected,"a flick scrolls and selects nothing")
	await end_case("a flick",-1,-1,true)
	window._move_scroll(before.scroll-window._scroll)
	await usable("after the swipes")

## Without a drag: a tap that wandered stays a tap, a hold that settled off
## the touch-down point and is let go there opens the detail.
func _in_place() -> void:
	for off: int in [0,3,6,9]:
		var at: Vector2 = tile+Vector2(0,off)
		await start_case()
		finger(tile,true)
		slide(at,tile)
		await process_frame
		finger(at,false)
		await frames(2)
		check(window.selected() == skill and not window.detail_is_open() and slot_ids() == before.slots and casts.is_empty(),"a tap that ends %d px off selects" % off)
		idle("a tap that ends %d px off" % off)
		window._stage()
		await start_case()
		finger(tile,true)
		slide(at,tile)
		await rest()
		finger(at,false)
		await frames(3)
		check(window.detail_is_open() and slot_ids() == before.slots and casts.is_empty(),"a hold %d px off, let go there, opens the detail" % off)
		window.close_detail()
		await frames(2)
		idle("a hold let go %d px off" % off)

## The threshold is in viewport units, so the window's size does not change it.
func _sizes() -> void:
	window._move_scroll(-window._scroll)
	for size: Vector2i in [Vector2i(1280,720),Vector2i(2400,1080)]:
		root.size = size
		await frames(10)
		if root.size != size:
			observed["window of "+str(size)] = "not available"
			continue
		var first: Dictionary = pick(other)
		if not check(not first.is_empty(),"a registrable skill at "+str(size)): continue
		skill = first.id; tile = first.at
		await start_case()
		await settled_carry(9,BELOW)
		await end_case("settled 9 px off in a window of "+str(size),BELOW)
		await start_swipe()
		await end_swipe("a swipe at 30 px/s in a window of "+str(size),await travel(tile,Vector2(0,-30),30.0))

## (c) The main thread stops for `ms`; what the finger did meanwhile arrives
## together, with the release in the same batch or a frame later.
func _hitches() -> void:
	for ms: int in HITCHES:
		for visible: int in [LEFT,BELOW]:
			var to: Vector2 = at_slot(visible)
			var where: String = " to slot %d" % visible
			await start_case()
			finger(tile,true)
			await wait_ms(80)
			OS.delay_msec(ms)
			await rest()
			await moves(tile,path(tile,to,8))
			finger(to,false)
			await end_case("%d ms hitch in the hold" % ms+where,visible)
			for together: bool in [true,false]:
				var release: String = " with the release" if together else ""
				await start_case()
				await hold()
				OS.delay_msec(ms)
				await moves(tile,path(tile,to,40),true)
				if not together: await process_frame
				finger(to,false)
				await end_case("%d ms hitch at the first move" % ms+where+release,visible)
				await start_case()
				await hold()
				var middle: Vector2 = tile.lerp(to,0.5)
				await moves(tile,path(tile,middle,6))
				OS.delay_msec(ms)
				await moves(middle,path(middle,to,30),true)
				if not together: await process_frame
				finger(to,false)
				await end_case("%d ms hitch in mid-drag" % ms+where+release,visible)
			# No frame ran between the hold and the moves (a hitch while
			# drawing). The engine joins queued drags of one finger into one.
			if ms > L.DETAIL_HOLD_SECONDS*1000.0:
				await start_case()
				finger(tile,true)
				OS.delay_msec(ms)
				await moves(tile,path(tile,to,1),true)
				finger(to,false)
				await end_case("the whole hold in a %d ms hitch" % ms+where,visible)
				await start_case()
				await engine_queue(ms,path(tile,to,40),to)
				await end_case("the whole hold in a %d ms hitch, engine queue" % ms+where,visible)
				# Drags delivered one by one instead.
				await start_case()
				finger(tile,true)
				OS.delay_msec(ms)
				await moves(tile,path(tile,to,150),true)
				finger(to,false)
				await end_case("the whole hold in a %d ms hitch, separate 3 px moves" % ms+where,visible)
				# The first batch ended while the finger was only 6 px on its way.
				await start_case()
				finger(tile,true)
				OS.delay_msec(ms)
				var near: Vector2 = tile+(to-tile).normalized()*6.0
				slide(near,tile)
				await process_frame
				await moves(near,path(near,to,8))
				finger(to,false)
				await end_case("the whole hold in a %d ms hitch, 6 px out after it" % ms+where,visible)
			# The press itself waited behind the hitch: no hold is measurable.
			await start_case()
			OS.delay_msec(ms)
			finger(tile,true)
			await moves(tile,path(tile,to,1),true)
			finger(to,false)
			await end_case("press, move and release after a %d ms hitch" % ms+where,-2,visible,true)
	await usable("after the hitches")

## The same gesture through Input's own queue: the main thread blocks after
## the nodes' _process, so the moves are flushed before it runs again.
func engine_queue(ms: int, points: Array[Vector2], to: Vector2) -> void:
	var screen: Transform2D = root.get_final_transform()
	for down: bool in [true,false]:
		if not down:
			await create_timer(0.0).timeout
			check(pointer.pointer == 0 and pointer.mode == "pending","the engine delivered the press")
			OS.delay_msec(ms)
			var last: Vector2 = tile
			for at: Vector2 in points:
				var move := InputEventScreenDrag.new()
				move.index = 0; move.position = screen*at; move.relative = screen.basis_xform(at-last)
				last = at
				Input.parse_input_event(move)
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = screen*(tile if down else to); event.pressed = down
		Input.parse_input_event(event)
		await process_frame

## (d) The limit is L.DETAIL_HOLD_SECONDS from press to first move.
func _hold_limit() -> void:
	var limit: int = int(L.DETAIL_HOLD_SECONDS*1000.0)
	for visible: int in [LEFT,BELOW]:
		for offset: int in [-60,15]:
			await start_case()
			finger(tile,true)
			OS.delay_msec(limit+offset)
			var held: int = Time.get_ticks_msec()-int(pointer.pressed_at)
			slide(at_slot(visible),tile)
			finger(at_slot(visible),false)
			var over: bool = held >= limit
			await end_case("held %s the limit to slot %d" % ["just over" if offset > 0 else "just under",visible],visible if over else -2,visible,not over)

## (f) Where the finger lets go.
func _targets() -> void:
	for visible: int in [TAKEN_LEFT,TAKEN_BELOW]:
		await start_case()
		await carry(at_slot(visible))
		await end_case("drop on occupied slot %d" % visible,visible)
	# Neighbouring slots touch: the boundary belongs to exactly one of them.
	await start_case()
	await carry((at_slot(2)+at_slot(3))*0.5)
	await frames(2)
	await end_case("drop on the edge of slots 2 and 3",2 if entry_id(world.quickslots[hud.quickslot_index(2)]) != "" else 3)
	var group_gap: Vector2 = (at_slot(4)+at_slot(5))*0.5
	var under: Vector2 = at_slot(LEFT)+Vector2(0,75)
	for spot: Array in [["between the two groups",group_gap],["under the quick slots",under],["on the field",Vector2(620,330)],["past the screen edge",Vector2(-40,500)]]:
		if not check(pointer._quickslot_target(spot[1]) == -1,"no quick slot "+str(spot[0])): continue
		await start_case()
		await carry(spot[1])
		await end_case("drop "+str(spot[0]),-1)
	# Back to the start, and on another skill of the list.
	for back: Vector2 in [Vector2(2,2),Vector2(-80,0)]:
		await start_case()
		await hold()
		await moves(tile,path(tile,tile+Vector2(-120,60),5))
		await moves(tile+Vector2(-120,60),path(tile+Vector2(-120,60),tile+back,5))
		finger(tile+back,false)
		await end_case("dropped back in the list at "+str(back),-1)
	await usable("after failed drops")

## (g) and (h).
func _fingers() -> void:
	var to: Vector2 = at_slot(BELOW)
	var middle: Vector2 = tile.lerp(to,0.5)
	for spot: Array in [["an occupied slot",at_slot(TAKEN_BELOW)],["the target",to],["the list",tile+Vector2(-80,60)],["the field",Vector2(400,400)]]:
		for late: bool in [false,true]:
			var label: String = "second finger on %s%s" % [spot[0],", lifted last" if late else ""]
			var at: Vector2 = spot[1]
			await start_case()
			await hold()
			await moves(tile,path(tile,middle,4))
			finger(at,true,1)
			slide(at+Vector2(0,-30),at,1)
			await process_frame
			check(pointer.pointer == 0 and pointer.mode == "drag",label+": the first finger keeps the skill")
			if not late: finger(at+Vector2(0,-30),false,1)
			await moves(middle,path(middle,to,4))
			finger(to,false)
			await frames(2)
			if late: finger(at+Vector2(0,-30),false,1)
			await end_case(label,BELOW)
	await start_case()
	finger(tile,true)
	await wait_ms(80)
	finger(at_slot(TAKEN_BELOW),true,1)
	finger(at_slot(TAKEN_BELOW),false,1)
	await rest()
	await moves(tile,path(tile,to,8))
	finger(to,false)
	await end_case("second finger taps an occupied slot in the hold",BELOW)
	for stage: String in ["in the hold","held still","over the target"]:
		await start_case()
		finger(tile,true)
		await wait_ms(80 if stage == "in the hold" else HOLD_MS)
		if stage == "over the target": await moves(tile,path(tile,to,8))
		finger(to if stage == "over the target" else tile,false,0,true)
		await end_case("touch canceled "+stage,-1)
	await usable("after canceled touches")

## (j) The game goes on while the finger carries the skill.
func _refreshes() -> void:
	for ms: int in [0,400]:
		await start_case()
		await hold()
		var to: Vector2 = at_slot(BELOW)
		var last: Vector2 = tile
		for at: Vector2 in path(tile,to,8):
			slide(at,last); last = at
			world._publish_player_hud(false)
			world._publish_player_quickslot_hud()
			hud.refresh_inventory(world.inventory)
			window.refresh_times()
			await process_frame
		if ms > 0:
			# Longer than the list's own 0.25 s refresh, then a late release.
			await wait_ms(300)
			OS.delay_msec(ms)
		finger(to,false)
		await end_case("HUD and list refreshed in mid-drag, %d ms hitch" % ms,BELOW)
	# The target gets another entry while the finger is on its way. The original
	# slots are not redrawn during a gesture and a drop never writes through a
	# picture that is out of date, so this drop may be refused: recorded.
	await start_case()
	await hold()
	var to: Vector2 = at_slot(BELOW)
	await moves(tile,path(tile,to,6))
	world._on_quickslot_assignment_requested(hud.quickslot_index(BELOW),"skill",other)
	await frames(2)
	before.slots = slot_ids()
	finger(to,false)
	await end_case("the target slot changed in mid-drag",-2,BELOW)
	await start_case()
	await carry(to)
	await end_case("the next drag after a changed target",BELOW)
	# The list is rebuilt under the finger (its tabs do this): the gesture's
	# window is gone. Whether it should survive is not known: recorded.
	await start_case()
	await hold()
	await moves(tile,path(tile,tile.lerp(to,0.5),4))
	window._stage()
	await process_frame
	await moves(tile.lerp(to,0.5),path(tile.lerp(to,0.5),to,4))
	finger(to,false)
	await end_case("the whole list rebuilt in mid-drag",-2,BELOW,true)
	await usable("after a rebuilt list")

## (i) A lower row, reached by swiping, keeps its own id and the scroll.
func _scrolled() -> void:
	var view: Vector2 = center(window._scroll_area())
	for turn: int in 8:
		if window._scroll <= window._scroll_min: break
		var end: Vector2 = view-Vector2(0,120)
		finger(view,true)
		await moves(view,path(view,end,2),true)
		finger(end,false)
		await frames(2)
	var low: Dictionary = pick(other)
	if not check(window._scroll < 0.0 and not low.is_empty() and low.id != skill,"a registrable skill in the scrolled rows"): return
	evidence["scrolled"] = [low.name,window._scroll]
	skill = low.id; tile = low.at
	for visible: int in [LEFT,BELOW]:
		await start_case()
		await carry(at_slot(visible))
		await end_case("scrolled list to slot %d" % visible,visible)
		await start_case()
		await hold()
		OS.delay_msec(400)
		await moves(tile,path(tile,at_slot(visible),40),true)
		finger(at_slot(visible),false)
		await end_case("scrolled list, 400 ms hitch, to slot %d" % visible,visible)
	await usable("in the scrolled list")
