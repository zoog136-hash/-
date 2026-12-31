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
##    deriving the stats again, and show what a full publish shows.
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
	ck(w._manual_item_input_pending(), "waiting: AUTO waits for the taps")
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
	w.queue_free()
	await process_frame
	_finish(report, true)
