extends SceneTree
## Run in a disposable profile with the pinned 523 definition, UI and image
## packs. Use actual Main touch input at 60 FPS. The first swipe ends just
## after the existing HUD update tick, while the gesture still owns its slot.
const QA = preload("res://tests/qa_class_selection.gd")
const TOUCH = 16
var world: Node
var hud: Node
var source: Node
var cases: Array[Dictionary] = []
var edits: Array[String] = []
var uses: Array[int] = []
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label)
	return ok

func point_at(index: int) -> Vector2:
	var control: Control = source.quickslot_control(index)
	return control.get_global_transform_with_canvas() * (control.size * Vector2(0.5, 0.42)) if is_instance_valid(control) else Vector2.INF

func screen_touch(at: Vector2, pressed: bool, index: int = TOUCH) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = root.get_final_transform() * at
	touch.pressed = pressed
	root.push_input(touch, false)

func mouse_twin(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var button := InputEventMouseButton.new()
		button.device = InputEvent.DEVICE_ID_EMULATION
		button.position = root.get_final_transform() * at
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		root.push_input(button, false)

func move(from: Vector2, to: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = TOUCH
	drag.position = root.get_final_transform() * to
	drag.relative = root.get_final_transform().basis_xform(to-from)
	root.push_input(drag, false)

func frame_wait(count: int) -> void:
	for frame: int in count: await process_frame

func wait_gap(start: int, millis: int) -> int:
	var frames: int = 0
	while Time.get_ticks_usec() - start < millis * 1000:
		await process_frame
		frames += 1
	return frames

func hold_until_hud_tick() -> bool:
	var last: float = hud.refresh_clock
	for index: int in 24:
		await process_frame
		var current: float = hud.refresh_clock
		if current > last + 0.06 and current >= 0.12: return true
		last = current
	return false

func sample(index: int, at: Vector2) -> Dictionary:
	var shown: Dictionary = source._quickslot_view._hits.get(index,{})
	var slot: int = hud.quickslot_index(index)
	return {"hit":not source.quickslot_hit_at(at).is_empty(),"show_slot":shown.get("slot",-1),"live_slot":slot,
		"show_auto":shown.get("entry",{}).get("auto",false),"live_auto":world.quickslots[slot].get("auto",false),
		"refresh_ms":roundi(hud.refresh_clock * 1000.0),"pointer":hud.pointer_transfer.pointer}

func swipe(index: int, step: Vector2, phase_release: bool) -> Dictionary:
	var origin: Vector2 = point_at(index)
	if not check(origin.is_finite() and root.get_visible_rect().has_point(origin) and root.get_visible_rect().has_point(origin + step), "the full swipe stays on screen"):
		return {"picked":false,"aligned":false,"start":Time.get_ticks_usec(),"release":Time.get_ticks_usec(),"at_release":{}}
	var started: int = Time.get_ticks_usec()
	screen_touch(origin, true)
	var picked: bool = hud.pointer_transfer.pointer == TOUCH and bool(hud.pointer_transfer.source.get("source_native",false))
	var last: Vector2 = origin
	for part: int in range(1,6):
		await process_frame
		var at: Vector2 = origin + step * float(part)/5.0
		move(last,at)
		last = at
	var committed_mode: String = hud.pointer_transfer.mode
	var aligned: bool = true
	if phase_release: aligned = await hold_until_hud_tick()
	var end_time: int = Time.get_ticks_usec()
	screen_touch(last,false)
	var release_us: int = Time.get_ticks_usec()
	mouse_twin(last)
	return {"picked":picked,"mode":committed_mode,"aligned":aligned,"start":started,"release":end_time,
		"duration_ms":roundi((end_time-started)/1000.0),"release_us":release_us-end_time,
		"at_release":sample(index,point_at(index))}

func exercise(index: int, step: Vector2, gap_ms: int, name: String, direction: String) -> void:
	await create_timer(.22).timeout
	edits.clear()
	uses.clear()
	var page_start: int = world._quickslot_pages()[0]
	var first: Dictionary = await swipe(index, step, true)
	var wait_frames: int = await wait_gap(first.release, gap_ms)
	var before_second: Dictionary = sample(index,point_at(index))
	var second: Dictionary = await swipe(index,-step,false)
	await frame_wait(2)
	var actor_auto: bool = bool(world.quickslots[hud.quickslot_index(index)].get("auto",false))
	var restored: bool = world._quickslot_pages()[0] == page_start if name == "page" else not actor_auto
	var receipt: Dictionary = {"control":name,"order":direction,"wanted_gap_ms":gap_ms,"gap_ms":roundi((second.start-first.release)/1000.0),
		"intervening_frames":wait_frames,"first":first,"second":second,"before_second":before_second,"edits":edits.duplicate(),"uses":uses.duplicate(),"restored":restored}
	cases.append(receipt)
	print("NATIVE_RELEASE_PAIR ",JSON.stringify(receipt))
	check(first.picked and first.aligned,"first %s starts on the native slot at %dms" % [name,gap_ms])
	check(before_second.hit and sample(index,point_at(index)).hit,"the releases publish their native slots without waiting for the periodic update at %dms" % gap_ms)
	check(wait_frames > 0,"a frame separates the two %s gestures at %dms" % [name,gap_ms])
	check(second.picked and restored,"the second %s gesture is accepted at %dms" % [name,gap_ms])
	var expected: Array = ["page","page"] if name=="page" else ["auto_on","auto_off"]
	check(edits==expected and uses.is_empty(),"the two gestures dispatch their own edits without an emulated extra press at %dms" % gap_ms)
	# Recover through the ordinary input if the fast pair was refused.
	if not restored:
		await create_timer(.22).timeout
		await swipe(index,-step,false)

func exercise_main() -> void:
	var ui: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var pin: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	if not check(not ui.is_empty() and not pin.is_empty() and FileAccess.get_sha256(ui.path_join("original_ui.json"))==pin
		and not FileAccess.file_exists("user://twilight_v20_save.json"),"fresh profile and pinned original UI"): return
	root.size = Vector2i(2048,919)
	Engine.max_fps = 60
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world),"original Main class entry"): return
	await frame_wait(24)
	hud = world.hud
	source = hud.original_main_ui_controller
	if not check(is_instance_valid(source) and source._quickslot_view.is_open(),"original slots are mounted, including icon resources"): return
	var slot_index: int = -1
	for i: int in range(10):
		var entry: Dictionary = world.quickslots[hud.quickslot_index(i)]
		if entry.get("kind") != "item" or not world._quickslot_auto_allowed(entry): continue
		var item: Dictionary = world._parse_enhancement_target(world._quickslot_item_reference(entry))
		var auto_item: Dictionary = world._quickslot_selected_auto_item(item,world._quickslot_item_record(item))
		if auto_item.get("spec",{}).get("kind") == "hp":
			slot_index = i
			break
	if not check(slot_index >= 0,"a normal original starter item supports AUTO"): return
	hud.quickslot_edit_requested.connect(func(action: String, _slot: int, _target: int) -> void: edits.append(action))
	hud.quickslot_pressed.connect(func(slot: int) -> void: uses.append(slot))
	for gap: int in [80,100,220]:
		await exercise(slot_index,Vector2(0,30),gap,"auto","down/up")
		await exercise(0,Vector2(-84,0),gap,"page","left/right")
	await potion_cooldown(slot_index)

func potion_cooldown(index: int) -> void:
	await create_timer(.22).timeout
	world.hp = maxi(1,floori(world._effective_max_hp() * 0.5))
	world.item_use_cooldowns.clear()
	var slot: int = hud.quickslot_index(index)
	var item: Dictionary = world.quickslots[slot]
	var before: int = world._quickslot_item_count(item)
	uses.clear()
	for tap: int in range(2):
		var at: Vector2 = point_at(index)
		screen_touch(at,true)
		check(hud.pointer_transfer.pointer==TOUCH,"an actual native tap reaches the slot during the cooldown test")
		await process_frame
		screen_touch(at,false)
		mouse_twin(at)
		if tap==0:
			check(world._quickslot_item_count(item)==before-1 and world.item_use_cooldowns.get(world.HP_POTION_COOLDOWN_KEY,0)>0,
				"the first touch consumes one potion and starts the normal cooldown")
			await wait_gap(Time.get_ticks_usec(),85)
	check(uses==[slot,slot] and world._quickslot_item_count(item)==before-1,
		"both distinct taps reach the action, emulated twins are ignored and the cooldown declines the second use")

func run() -> void:
	await exercise_main()
	if is_instance_valid(world): world.queue_free()
	await process_frame
	print("ORIGINAL_UI_QUICKSLOT_RELEASE_MAIN_RESULT ",JSON.stringify({"checks":checks,"pairs":cases.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
