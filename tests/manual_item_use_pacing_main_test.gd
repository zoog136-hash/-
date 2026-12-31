extends SceneTree
## 523.1870: consecutive bag taps of an item gave single frames of 3.3-4.1 s:
## 7-9 uses ran in one frame (item.use_native, item.consume_hud with a full
## HUD publish and a save each, ~430 ms a use on the phone), because every
## tap made during one long frame ran in the next. In a frame with real
## input, World runs at most MANUAL_ITEM_USES_PER_INPUT_FRAME bag/quickslot
## uses; later taps of that frame run on the following frames in order.
## Actual Main with the installed original 523 pack, an original direct-EXP
## item (ItemClass 170204, +1,000,000 EXP a use before bonuses, a full HUD
## publish and a sealed save each), nine held units:
## 1. nine bag uses in a frame without input (code path): all nine run at
##    once, as before;
## 2. nine bag taps in a frame with real input: the first runs at once, the
##    others one per following frame, in order; none dropped, none twice;
## 3. both give the same EXP, the same remaining stack, and the saved file
##    holds the same EXP and stack as the live world.
## 4. (523.2403: 69 uses in one 33 s frame) nine real touches of the quick
##    slot, which pointer_transfer.gd takes before World._input: the same
##    pacing, no more uses than taps, and the uses that waited publish their
##    HUD together, once they are through;
## 5. an experience item, a box and an owned card's copy publish without
##    deriving the stats again, and show what a full publish shows;
## 6. what happens while taps wait (independent review): a map loading takes
##    the taps behind its scroll, a window takes the taps on the slots it
##    covers, one the player opened takes none that came before it, AUTO still
##    drinks an HP potion, a loaded save starts without them, a level gained shows at once.
## Recorded: the longest frame and the frames used for each case.
const FRESH = preload("res://tests/support/fresh_start.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ID: int = 170204
const USES: int = 9
var checks: int = 0
var failures: Array[String] = []

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MANUAL_ITEM_USE_PACING_FAIL ", label)
	return ok

var aside: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func _finish(report: Dictionary, ran: bool) -> void:
	report["checks"] = checks
	report["failures"] = failures
	FRESH.restore(aside)
	print("MANUAL_ITEM_USE_PACING_RESULT ", JSON.stringify(PRESENCE.partial(report, ran, "paced manual item uses on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The held stack of the item: [uid, remaining] ("" and 0 when none).
func _stack(w: Node) -> Array:
	for uid: String in w.item_instances:
		var proof: Dictionary = STACK.proof(w, uid)
		if proof.get("receipt", {}).get("item_class_id") == ID and int(proof.get("remaining", 0)) > 0: return [uid, int(proof.remaining)]
	return ["", 0]

func _saved(w: Node) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	return value if value is Dictionary else {}

## Nine bag taps of the stack in one frame; `with_input` marks the frame as a
## real input frame. Records the uses applied in the tap frame, the frames
## until every tap ran, the longest frame (from the tap frame on) and the
## EXP gained.
func _taps(w: Node, uid: String, with_input: bool) -> Dictionary:
	var reference: String = str(w.item_instances[uid].name) + "@@@" + uid
	await process_frame
	var frame_start: int = Time.get_ticks_usec()
	if with_input and w.get("_manual_use_queue") != null:
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		w._input(touch)
	var exp_before: int = int(w.experience)
	var held_before: int = int(_stack(w)[1])
	for i: int in USES: w.hud.inventory_item_activated.emit(reference)
	var applied_now: int = held_before - int(_stack(w)[1])
	var times: Array = []
	var last: int = frame_start
	var frames: int = 0
	while frames < 60:
		await process_frame
		var now: int = Time.get_ticks_usec()
		times.append(now - last)
		last = now
		frames += 1
		if int(_stack(w)[1]) == 0 and (w.get("_manual_use_queue") == null or (w._manual_use_queue as Array).is_empty()): break
	var longest: int = 0
	for t: int in times: longest = maxi(longest, t)
	return {"applied_in_tap_frame": applied_now, "frames": frames, "max_ms": longest / 1000, "first_frame_ms": int(times[0]) / 1000 if not times.is_empty() else -1,
		"exp_delta": int(w.experience) - exp_before, "remaining": int(_stack(w)[1])}

func _shown(w: Node) -> String:
	return JSON.stringify(w.hud.character_state, "", true, true)

func _touch(at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = root.get_final_transform() * at
	touch.pressed = pressed
	Input.parse_input_event(touch)

func _touches(w: Node) -> void:
	if not ck(INV.commit(w, [{"item_class_id":ID, "amount":USES + 3, "bless_raw":1, "enchant":0}], {"kind":"qa_manual_use_pacing"}), "touch: units stored"): return
	var held: Array = _stack(w)
	w.quickslots[0] = {"kind":"item", "id":str(w.item_instances[held[0]].name) + "@@@" + str(held[0])}
	w._update_hud()
	for i: int in 5: await process_frame
	w.item_use_cooldowns.clear()
	var slot: Control = w.hud.pointer_transfer._quickslot_control(0)
	var at: Vector2 = slot.get_global_transform_with_canvas() * (slot.size * .5)
	var published: int = int(w.hud_publish_counts.full) + int(w.hud_publish_counts.bag_changes)
	for i: int in USES:
		_touch(at, true)
		_touch(at, false)
	Input.flush_buffered_events()
	ck(int(held[1]) - int(_stack(w)[1]) == w.MANUAL_ITEM_USES_PER_INPUT_FRAME, "touch: nine taps in a frame use one unit in it: %d left of %d" % [int(_stack(w)[1]), int(held[1])])
	for i: int in 40:
		await process_frame
		if (w._manual_use_queue as Array).is_empty(): break
	await process_frame
	ck(int(_stack(w)[1]) == 3, "touch: nine taps use nine units, not one more: %d left" % int(_stack(w)[1]))
	var publishes: int = int(w.hud_publish_counts.full) + int(w.hud_publish_counts.bag_changes) - published
	ck(publishes >= 2 and publishes < USES and not w._manual_use_hud.is_valid(), "touch: the waiting uses share their HUD publish: %d for %d uses" % [publishes, USES])
	_same_as_full(w, "touch")
	ck(int(_saved(w).get("experience", -1)) == int(w.experience), "touch: the save holds the live EXP")

## Taps that wait keep to what the tap meant (review of the first version).
func _waiting_uses(w: Node) -> void:
	var held: Array = _stack(w)
	if not ck(int(held[1]) == 3, "waiting: three units are left"): return
	var entry: Dictionary = {"kind":"item", "id":str(w.item_instances[held[0]].name) + "@@@" + str(held[0])}
	w.item_use_cooldowns.clear()
	w._manual_use_queue = [["quickslot", "없는 묶음@@@gone", "", entry]]
	w._drain_manual_item_uses()
	ck(int(_stack(w)[1]) == 2, "waiting: the slot's present stack is used, not the reference of the tap: %d" % int(_stack(w)[1]))
	ck(w._manual_use_queue.is_empty() and not w._manual_use_hud.is_valid(), "waiting: nothing is left to publish")
	w._manual_use_queue = [["quickslot", entry.id, "", entry]]
	ck(w._waiting_tap_items().keys() == [str(w.item_instances[held[0]].name)], "waiting: AUTO leaves the tapped item to the taps")
	w.hud.set_meta("patch523_reward_choice", w.hud)
	w._manual_use_frame = -1 # The next frame.
	w._drain_manual_item_uses()
	w.hud.remove_meta("patch523_reward_choice")
	ck(int(_stack(w)[1]) == 2 and w._manual_use_queue.is_empty(), "waiting: a chooser opened by an earlier use takes the later taps")
	# Different light publishes of one method are not the same publish.
	w._manual_use_holds_hud = true
	w._publish_item_use(w.publish_hud.bind(w.HUD_VITALS | w.HUD_ITEMS, true))
	w._publish_item_use(w.publish_hud.bind(w.HUD_ITEMS, true))
	w._manual_use_holds_hud = false
	ck(w._manual_use_hud.get_method() == "_publish_player_hud", "waiting: two different publishes are shown by the full one")
	w._manual_use_hud = Callable()

func _same_as_full(w: Node, label: String) -> void:
	var light: String = _shown(w)
	w._update_hud()
	ck(light == _shown(w), label + ": what is shown is what a full publish shows")

## One use each, from the bag's code path.
func _light_uses(w: Node) -> void:
	for id: int in [ID, 121713, 1067]:
		var item: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
		if not ck(not item.is_empty() and INV.commit(w, [{"item_class_id":id, "amount":3, "bless_raw":1, "enchant":0}], {"kind":"qa_light_use"}), "%d: units stored" % id): continue
		var uid: String = ""
		for held: String in w.item_instances:
			if STACK.proof(w, held).get("receipt", {}).get("item_class_id") == id: uid = held
		w._update_hud()
		for expect_light: bool in [id == ID, true]:
			var owned: Dictionary = w.card_draw_fusion.owned.duplicate(true)
			var full: int = int(w.hud_publish_counts.full)
			w.item_use_cooldowns.clear()
			w._activate_inventory_input(str(w.item_instances[uid].name) + "@@@" + uid)
			w._finish_background_save(true)
			var new_card: bool = owned != w.card_draw_fusion.owned
			ck((int(w.hud_publish_counts.full) == full) == (not new_card), "%d: a full publish only for a new card (new %s, %d)" % [id, new_card, int(w.hud_publish_counts.full) - full])
			if expect_light and id == 1067: ck(not new_card, "1067: the second copy is a spare")
			_same_as_full(w, str(id))
			await process_frame

const TELEPORT: int = 313 # 순간이동 주문서 (각인)
const RESET: int = 1122 # 회상의 촛불: asks in a confirmation over the slots.
const POTION: int = 233

func _held(w: Node, id: int) -> Array:
	for uid: String in w.item_instances:
		var proof: Dictionary = STACK.proof(w, uid)
		if proof.get("receipt", {}).get("item_class_id") == id and int(proof.get("remaining", 0)) > 0: return [uid, int(proof.remaining)]
	return ["", 0]

## How many units of the item were used since _two_slots.
var _stored: Dictionary = {}
func _used(w: Node, id: int) -> int: return int(_stored[id]) - int(_held(w, id)[1])

## Ten more of the experience item and of `other`, on the slots 0 and 1.
func _two_slots(w: Node, other: int) -> bool:
	w.item_use_cooldowns = {}
	w.hp = w._effective_max_hp()
	if not INV.commit(w, [{"item_class_id":ID, "amount":10, "bless_raw":1, "enchant":0}, {"item_class_id":other, "amount":10, "bless_raw":1, "enchant":0}], {"kind":"qa_waiting_taps"}): return false
	for slot: int in 2:
		var id: int = [ID, other][slot]
		_stored[id] = _held(w, id)[1]
		var uid: String = _held(w, id)[0]
		if uid.is_empty(): return false
		w.quickslots[slot] = {"kind":"item", "id":str(w.item_instances[uid].name) + "@@@" + uid}
	w._update_hud()
	return true

func _tap_slots(w: Node, slots: Array) -> void:
	for index: int in slots:
		var slot: Control = w.hud.pointer_transfer._quickslot_control(index)
		var at: Vector2 = slot.get_global_transform_with_canvas() * (slot.size * .5)
		_touch(at, true)
		_touch(at, false)
	Input.flush_buffered_events()

## Until nothing waits and no map loads; the number of loadings seen.
func _settle(w: Node) -> int:
	var loads: int = 0
	var loading: bool = false
	var quiet: int = 0
	var until: int = Time.get_ticks_msec() + 90000
	while quiet < 5 and Time.get_ticks_msec() < until:
		var busy: bool = w.MAP_LOADING.busy(w)
		if busy and not loading: loads += 1
		loading = busy
		quiet = quiet + 1 if not busy and (w._manual_use_queue as Array).is_empty() else 0
		await process_frame
	return loads

func _while_taps_wait(w: Node) -> void:
	await QA.wait_for_aden_source(self, w)
	var hud: Node = w.hud
	w._clear_monsters()
	w.ui_preferences.edited_quickslots[w.job_class] = true
	# The scroll behind another item, tapped three times, then the item again.
	if ck(_two_slots(w, TELEPORT), "loading: items stored"):
		for i: int in 5: await process_frame
		_tap_slots(w, [0, 1, 1, 1, 0])
		var loads: int = await _settle(w)
		ck(loads == 1 and _used(w, TELEPORT) == 1, "loading: one scroll and one move, %d used, %d moves" % [_used(w, TELEPORT), loads])
		ck(_used(w, ID) == 1, "loading: the item tapped behind the scroll is not used after the move: %d used" % _used(w, ID))
	if ck(_two_slots(w, RESET), "window: items stored"):
		for i: int in 5: await process_frame
		_tap_slots(w, [0, 1, 0, 0])
		await _settle(w)
		var layer: String = hud.open_layer()
		ck(not layer.is_empty() and _used(w, ID) == 1, "window: nothing is used behind the window (%s) a waiting use opened: %d used" % [layer, _used(w, ID)])
		ck(_used(w, RESET) == 0, "window: nothing is confirmed in it")
		for dialog: Node in hud.get_node("Root").get_children():
			if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()
		for i: int in 3: await process_frame
		_tap_slots(w, [0, 0, 0])
		var slot: Control = hud.pointer_transfer._quickslot_control(0)
		w._on_inventory_item_activated(w.quickslots[1].id) # The player opens it now.
		ck(hud.pointer_transfer._source_at(slot.get_global_transform_with_canvas() * (slot.size * .5)).is_empty(), "window: it covers the slot")
		await _settle(w)
		ck(_used(w, ID) == 4, "window: the taps made before the player opened one are all used: %d used" % _used(w, ID))
		for dialog: Node in hud.get_node("Root").get_children():
			if dialog.name == "TwilightConfirmation" and dialog.has_method("dismiss"): dialog.dismiss()
		for i: int in 3: await process_frame
	if ck(_two_slots(w, POTION), "AUTO: items stored"):
		for slot: Dictionary in [w.quickslots[0], w.quickslots[1]]: slot.merge({"id":str(slot.id).get_slice("@@@", 0), "auto":true}, true)
		w.set_consumable_auto_settings({"hp_enabled":true, "hp_percent":70})
		await process_frame
		w._manual_use_queue = [["quickslot", w.quickslots[0].id, "", w.quickslots[0], null]]
		w.hp = w._effective_max_hp() / 5; w.auto_item_clock = 0.0; w._manual_item_use_frame = -1
		w._run_auto_item_quickslots(0.1)
		ck(_used(w, POTION) == 1, "AUTO: the HP potion does not wait for the taps of another item: %d used" % _used(w, POTION))
		w.item_use_cooldowns = {}
		w._manual_use_queue = [["quickslot", w.quickslots[1].id, "", w.quickslots[1], null]]
		w.hp = w._effective_max_hp() / 5; w.auto_item_clock = 0.0
		w._run_auto_item_quickslots(0.1)
		ck(_used(w, POTION) == 1, "AUTO: a tapped potion is left to its tap: %d used" % _used(w, POTION))
		w._manual_use_queue = []
	if ck(_two_slots(w, 8511), "AUTO: boxes stored"):
		# An AUTO slot names its item, not one stack.
		w.quickslots[1] = {"kind":"item", "id":str(w.quickslots[1].id).get_slice("@@@", 0), "auto":true}
		for waits: bool in [true, false]:
			w._manual_use_queue = [["quickslot", w.quickslots[0].id, "", w.quickslots[0], null]] if waits else []
			w._finish_background_save(true)
			w.auto_item_clock = 0.0; w._auto_box_wait = 0.0; w._manual_item_use_frame = -1
			w._run_auto_item_quickslots(0.1)
			ck(_used(w, 8511) == (0 if waits else 1), "AUTO: a box waits for the taps (%s): %d used" % [waits, _used(w, 8511)])
		w._finish_background_save(true)
		w.set_consumable_auto_settings({"hp_enabled":false})
	if ck(_two_slots(w, POTION), "level: items stored"):
		w.exp_need = 1; w.experience = 0
		var before: int = w.level
		w._manual_use_queue = []
		for i: int in 3: w._manual_use_queue.append(["quickslot", w.quickslots[0].id, "", w.quickslots[0], null])
		w._manual_use_frame = -1
		w._drain_manual_item_uses()
		ck(w.level > before and w._manual_use_queue.size() == 2, "level: a waiting use gains a level while two more wait")
		ck(int(hud.character_state.level) == w.level and int(hud.character_state.max_hp) == w._effective_max_hp(), "level: the new level and HP limit show at once: %s of %s" % [hud.character_state.level, w.level])
		w._save_game(true)
		var before_load: int = _used(w, ID)
		w._load_game(true)
		ck(w._manual_use_queue.is_empty(), "load: the restored game starts without the waiting taps")
		for i: int in 4: await process_frame
		ck(before_load == 1 and _used(w, ID) == 1, "load: none of them is used on it: %d used" % _used(w, ID))

func _run() -> void:
	# A new character, not whatever save an earlier check of the lane left.
	aside = FRESH.set_aside()
	ck(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.save_timer = -100000
	ck(QA.enter_game(w), "actual Main enters")
	for i: int in 30: await process_frame
	var start: String = FRESH.start_problem(w)
	ck(start.is_empty(), "the check starts with a new living character in the start village: %s" % start)
	w.field_population.set_process(false); w.player.set_physics_process(false)
	var item: Dictionary = D.variant_item(D.definition_id(str(ID)).get("native_record", {}), 1)
	if item.is_empty() or STACK.profile(item).get("kind") != "exact_experience":
		w.queue_free(); await process_frame
		_finish({}, false); return
	w.level = 46; w.exp_need = 900000000000; w.experience = 0
	var report: Dictionary = {}
	for case: String in ["no_input", "input"]:
		if not ck(INV.commit(w, [{"item_class_id":ID, "amount":USES, "bless_raw":1, "enchant":0}], {"kind":"qa_manual_use_pacing"}), case + ": nine original units stored"): break
		var held: Array = _stack(w)
		if not ck(int(held[1]) == USES, case + ": one physical stack of nine: %s" % str(held)): break
		w.item_use_cooldowns.clear()
		var result: Dictionary = await _taps(w, str(held[0]), case == "input")
		report[case] = result
		ck(int(result.remaining) == 0 and int(result.exp_delta) > 0, case + ": all nine uses applied, none dropped: " + str(result))
		var saved: Dictionary = _saved(w)
		ck(int(saved.get("experience", -1)) == int(w.experience), case + ": the save holds the live EXP")
		ck(not (saved.get("item_instances", {}) as Dictionary).has(str(held[0])), case + ": the save holds no unit of the used stack")
	if report.has("no_input") and report.has("input"):
		ck(int(report.input.exp_delta) == int(report.no_input.exp_delta), "paced and unpaced taps give the same EXP (same level): %d / %d" % [int(report.input.exp_delta), int(report.no_input.exp_delta)])
	if report.has("no_input"):
		ck(int(report.no_input.applied_in_tap_frame) == USES, "a frame without input runs every use at once (code and tests unchanged)")
	var paced: Variant = w.get_script().get_script_constant_map().get("MANUAL_ITEM_USES_PER_INPUT_FRAME")
	if report.has("input") and paced != null:
		ck(int(report.input.applied_in_tap_frame) == int(paced), "an input frame runs only the paced number of uses at once: " + str(report.input))
		ck(int(report.input.frames) >= int(ceil(float(USES - int(paced)) / float(paced))), "the remaining uses run on following frames, in turn: " + str(report.input))
	await _touches(w)
	_waiting_uses(w)
	await _light_uses(w)
	await _while_taps_wait(w)
	w.queue_free()
	await process_frame
	_finish(report, true)
