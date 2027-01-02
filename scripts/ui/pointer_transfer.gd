extends Node

# One pointer owns one gesture. Input is captured through release/cancel, even
# outside the source window. Source references are IDs, never array positions.
signal capture_finished

const L = preload("res://scripts/ui/reference_layout.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
var hud: Node
var pointer: int = -2
var source: Dictionary = {}
var origin: Vector2
var position: Vector2
var elapsed: float = 0
var pressed_at: int = 0
## A touch end is only read at the next frame's input flush, so the time to
## a release includes any stalled frame in between (369 ms and 1089 ms in
## the 523 skill sweep): a one-frame quick slot tap became a 0.3-2 s
## stationary hold below pickup, which does nothing and says nothing. The
## release and the hold timer therefore use the time the finger is known to
## have been down: `down_seen_at` is the end of the last frame that finished
## while it was still captured (set from _process; `_frame_end_at` is noted
## once a frame's processing is done). A real hold whose release lands in a
## stalled frame may read up to that frame shorter, so it may act as a tap:
## a tap uses the slot or says why, a misread hold is silently dropped.
var down_seen_at: int = 0
var _frame_end_at: int = 0
var mode: String = ""
var preview: TextureRect
var hint: Label
var remove_target: Button
var suppress_click: bool = false
var handled_touch_at: int = -1000
var handled_touch_position: Vector2
var last_tap_id: String = ""
var last_tap_at: int = -1000
var last_tap_position: Vector2
var last_tap_touch: bool = false
const DOUBLE_TAP_MS: int = 360
## How far a finger may wander in a long press on a skill. The original has
## ConstantData row 1001 LongPressMoveThreshold = 10. Its unit is not stated;
## in points of the original 1200x675 design it is 10.7 of the 1280x720 units
## the events use, so this list's own scroll distance (10) bounds it: a finger
## is either in a hold or past it, with nothing in between. For the platform
## values it was compared with see docs/original_ui523_approx.md.
const SKILL_HOLD_MOVE_PX: float=L.TOUCH_SCROLL_DISTANCE
## Within that distance a slow swipe looks like a hold that settled off the
## touch-down point. The swipe keeps getting farther away; the hold does not
## for this long (Android's TAP_TIMEOUT, its limit between tap and scroll).
const SKILL_HOLD_REST_MS: int=100
## Getting farther by up to this much is touch noise, not travel.
const SKILL_HOLD_NOISE_PX: float=1.0
## Without a frame to watch it, only a finger that was last seen this close to
## the touch-down point is taken to have rested since.
const SKILL_HOLD_UNSEEN_PX: float=3.0
var skill_hold_moved: bool = false
var skill_hold_extent: float = 0.0
var skill_hold_extent_at: int = 0
## The hold was complete when the finger began to leave.
var skill_hold_done: bool = false

func reset_tap_history() -> void:
	last_tap_id = ""
	last_tap_at = -1000

func configure(controller: Node) -> void:
	hud = controller
	preview = TextureRect.new()
	preview.name = "PointerTransferPreview"
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size = Vector2(62,62)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.z_index = 350
	hud.get_node("Root").add_child(preview)
	hint = UI.label("",13,UI.GOLD)
	hint.z_index = 351
	hud.get_node("Root").add_child(hint)
	remove_target = UI.button("슬롯 해제",Callable(),Vector2(118,40))
	remove_target.name = "QuickslotRemoveTarget"
	remove_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	remove_target.z_index = 349
	hud.get_node("Root").add_child(remove_target)
	cancel()
	get_viewport().size_changed.connect(cancel)
	get_window().focus_exited.connect(cancel)

func _notification(what: int) -> void:
	# The app goes to the back: a held charge must not shoot on return.
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and source.has("charge"): cancel()

## The 총사 whose 매지컬 샷 slot this is and who holds it to charge
## (gunner_runtime523.gd), or null: every other slot and character.
func _charger(entry: Dictionary) -> RefCounted:
	if str(entry.get("kind","")) != "skill" or not hud.pending_quickslot_binding.is_empty(): return null
	var skills: Variant = hud.get_parent().get("original_skills")
	return skills.gunner if skills != null and skills.gunner.charges(entry) else null

## The pressed slot is one held to charge, also when the charge was refused:
## the stick keeps walking.
func holds_charge_slot() -> bool: return pointer != -2 and source.has("area")

## The held 매지컬 샷 slot past the time of a tap. False: refused, the slot is
## held like any other (it can be picked up and moved).
func _hold_charge() -> bool:
	if hud.open_layer() not in ["", source.layer]:
		cancel()
		return true
	if mode == "charge": return true
	var begun: int = source.charge.hold(L.DETAIL_HOLD_SECONDS)
	if begun < 0: source.erase("charge")
	elif begun > 0:
		mode = "charge"
		reset_tap_history()
	return begun >= 0

func inside(control: Control, point: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return false
	if not Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*point): return false
	var parent: Node = control.get_parent()
	while parent!=null:
		if parent is Control and parent.clip_contents and not Rect2(Vector2.ZERO,parent.size).has_point(parent.get_global_transform_with_canvas().affine_inverse()*point): return false
		parent = parent.get_parent()
	return true

func _quickslot_control(index: int) -> Control:
	return hud.original_quickslot_control(index) if hud.has_method("original_quickslot_control") else hud.v20_quickslot_buttons[index]

func _source_at(point: Vector2) -> Dictionary:
	if hud.class_picker_initial: return {}
	for child: Node in hud.get_node("Root").get_children():
		if child.name == "TwilightConfirmation" and not child.is_queued_for_deletion(): return {}
	if hud.has_method("original_drop_confirm_is_open") and hud.original_drop_confirm_is_open(): return {}
	if hud.has_method("original_inventory_hit_at"):
		var native: Dictionary=hud.original_inventory_hit_at(point)
		if not native.is_empty():return native
	if hud.has_method("original_source_pointer_capture_blocked") and hud.original_source_pointer_capture_blocked(point):return {}
	if hud.has_method("original_skill_window_hit_at"):
		var native_skill: Dictionary=hud.original_skill_window_hit_at(point)
		if not native_skill.is_empty():return native_skill
	# A quick slot below an open original window is not shown: it takes no press.
	var covered: bool=hud.has_method("original_window_covers_point") and hud.original_window_covers_point(point)
	if not covered and hud.has_method("original_quickslot_hit_at") and (not hud.workspace.visible or not inside(hud.workspace,point)):
		var native: Dictionary=hud.original_quickslot_hit_at(point)
		if not native.is_empty():return native
	for i: int in range(hud.v20_quickslot_buttons.size()):
		if not covered and inside(hud.v20_quickslot_buttons[i],point) and (not hud.workspace.visible or not inside(hud.workspace,point)):
			var slot: int = hud.quickslot_index(i)
			return {"from":"quick","slot":slot,"visible":i,"entry":hud.get_parent().quickslots[slot].duplicate(true),"texture":hud.quickslot_icons[i].texture}
	var bag: Control = hud.lineage_inventory_ui
	if bag.is_visible_in_tree() and bag.inventory_panel.visible:
		if bag.detail_active and inside(bag.detail_panel,point):
			if Time.get_ticks_msec()-last_tap_at > DOUBLE_TAP_MS or not bag.slot_buttons.has(last_tap_id) or not inside(bag.slot_buttons[last_tap_id],point) or point.distance_to(last_tap_position) > 24.0:
				return {}
		for id: String in bag.slot_buttons:
			var button: Control = bag.slot_buttons[id]
			if inside(button,point):
				var record: Dictionary = bag._find_item_record(id)
				return {"from":"inventory","id":id,"entry":{"kind":"item","id":bag._base_item_name(id)},"texture":bag._icon_for_reference(record,bag._base_item_name(id),id)}
	if hud.active_section == "warehouse" and is_instance_valid(hud.transaction_view):
		var view: Control = hud.transaction_view
		if view.mode.selected == 1 and inside(view.listing,point):
			var local: Vector2 = view.listing.get_global_transform_with_canvas().affine_inverse()*point
			var index: int = view.listing.get_item_at_position(local,true)
			if index >= 0 and index < view.entries.size():
				var entry: Dictionary = view.entries[index]
				var id: String = str(entry.name)+("@@@"+str(entry.instance_id) if not str(entry.instance_id).is_empty() else "")
				return {"from":"warehouse","id":id,"entry":{"kind":"item","id":str(entry.name)},"texture":view.listing.get_item_icon(index)}
	if hud.active_section == "skills" and is_instance_valid(hud.skills_view):
		var view: Node = hud.skills_view
		if inside(view.cards,point):
			var local: Vector2 = view.cards.get_global_transform_with_canvas().affine_inverse()*point
			var index: int = view.cards.get_item_at_position(local,true)
			if index >= 0 and index < view.filtered.size():
				var record: Dictionary = view.filtered[index]
				return {"from":"skill","id":str(record.get("id",record.name)),"entry":{"kind":"skill","id":str(record.get("id",record.name))},"texture":view.cards.get_item_icon(index)}
	return {}

## Taps and drags of the bag's and the quick slots (phone span "input.slots").
func _input(event: InputEvent) -> void:
	if hud == null: return
	var started: int = FRAME_HITCH.now()
	_take(event)
	FRAME_HITCH.detail("input.slots", started)

func _take(event: InputEvent) -> void:
	# The original and fallback reward choice must get their own touch while
	# the bag is still open, without falling through to physical drag or use.
	if hud.has_method("reward_choice_blocks_pointer") and hud.reward_choice_blocks_pointer():
		cancel()
		reset_tap_history()
		return
	# The reveal lives above HUD in another CanvasLayer; quickslot hit testing
	# must yield without consuming native transport-button touches.
	if (hud.has_method("is_card_reveal_busy") and hud.is_card_reveal_busy()) or (hud.has_method("is_option_awakening_busy") and hud.is_option_awakening_busy()):
		cancel()
		reset_tap_history()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and pointer != -2:
		cancel()
		get_viewport().set_input_as_handled()
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Godot may send a mouse event after the native touch release. The UI
		# gesture already committed; consuming its matching synthetic event
		# prevents the underlying button from using the newly bound item.
		if pointer >= 0 or (event is InputEventMouse and Time.get_ticks_msec()-handled_touch_at < 200 and event.position.distance_to(handled_touch_position) < 3):
			get_viewport().set_input_as_handled()
		return
	var press: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed or event is InputEventScreenTouch and event.pressed and not event.canceled
	if press:
		if pointer != -2:
			# Another finger still moves the stick and aims during a charge.
			if source.has("charge") and event is InputEventScreenTouch and event.index != pointer and _source_at(event.position).is_empty(): return
			get_viewport().set_input_as_handled()
			return
		var candidate: Dictionary = _source_at(event.position)
		if candidate.is_empty():
			reset_tap_history()
			return
		pointer = event.index if event is InputEventScreenTouch else -1
		source = candidate
		origin = event.position
		position = origin
		if source.from == "quick":
			var charger: RefCounted = _charger(source.entry)
			if charger != null:
				var slot: Control = _quickslot_control(int(source.visible))
				source.merge({"charge":charger,"layer":hud.open_layer(),"area":slot.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,slot.size)})
		elapsed = 0
		pressed_at = Time.get_ticks_msec()
		down_seen_at = pressed_at
		_frame_end_at = pressed_at
		skill_hold_extent = 0.0
		skill_hold_extent_at = pressed_at
		skill_hold_done = false
		mode = "pending"
		set_process(true)
		suppress_click = false
		if pointer >= 0:
			handled_touch_at = Time.get_ticks_msec()
			handled_touch_position = event.position
		get_viewport().set_input_as_handled()
		return
	if pointer == -2:return
	var skill_window: bool=bool(source.get("source_skill_window",false))
	if skill_window and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		# A second finger must never scroll or tap the view below this owner.
		if event.index!=pointer:
			get_viewport().set_input_as_handled()
			return
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.index == pointer:
		handled_touch_at = Time.get_ticks_msec()
		handled_touch_position = event.position
	var move: bool = event is InputEventMouseMotion and pointer == -1 or event is InputEventScreenDrag and event.index == pointer
	var release: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and pointer == -1 or event is InputEventScreenTouch and event.index == pointer and not event.pressed
	if event is InputEventScreenTouch and event.index == pointer and event.canceled:
		_quick_pull_at_touch_end(event.position)
		cancel()
		get_viewport().set_input_as_handled()
		return
	if skill_window and (move or release) and not _native_skill_gesture_is_live():
		cancel()
		get_viewport().set_input_as_handled()
		return
	# A window that opened over the held quick slot (a level-up, another finger's
	# tap) hides it: its release must not use the potion or skill below.
	if (move or release) and source.get("from") == "quick" and hud.has_method("original_window_covers_point") and hud.original_window_covers_point(origin):
		cancel()
		get_viewport().set_input_as_handled()
		return
	if mode == "charge" and (move or release):
		position = event.position
		source.charge.hold_outside(not source.area.has_point(position))
		if release:
			mode = "charged"
			source.charge.release()
			_finish_gesture()
		get_viewport().set_input_as_handled()
		return
	if move:
		# A move after a busy frame keeps the wall-clock hold: a real
		# stationary hold must not need a timer tick (skill scroll drag test).
		elapsed = float(Time.get_ticks_msec()-pressed_at)/1000.0
		var previous: Vector2 = position
		position = event.position
		var distance: Vector2 = position-origin
		var scroll_delta: float=position.y-previous.y
		if skill_window and mode == "pending": _track_skill_hold(distance.length())
		if skill_window and distance.length() > L.TOUCH_SCROLL_DISTANCE: skill_hold_moved = true
		if mode == "pending" and distance.length() > (L.TOUCH_SCROLL_DISTANCE if pointer >= 0 else L.MOUSE_DRAG_DISTANCE):
			if skill_window:
				# Once a vertical swipe wins, leaving the view or reaching a
				# quick slot must never turn it into an assignment or a tap.
				var vertical: bool=absf(distance.y)>absf(distance.x)*1.25
				mode="drag" if not source.entry.is_empty() and (skill_hold_done or not vertical) else "scroll"
				if mode=="scroll":scroll_delta=distance.y
			elif source.from in ["inventory","quick"]:
				# Classify once. A swipe that began before pickup never becomes
				# a transfer, even after a pause or a return to the origin.
				# A quick pull on a slot whose moves waited behind a stalled
				# frame is no hold: count the time the finger was seen down.
				var held: float = elapsed if source.from == "inventory" else _observed_held_ms()/1000.0
				if held >= _pickup_seconds():
					mode = "drag"
				elif source.from == "inventory":
					mode = "scroll" if absf(distance.y) > absf(distance.x)*1.25 and inside(_inventory_gesture_frame(),origin) else "cancel"
				elif absf(distance.x) > absf(distance.y)*1.5:
					# 설정 > 퀵 슬롯 좌/우 드래그 잠금: the swipe does nothing.
					mode = "cancel" if PREFS.setting(PREFS.DRAG_LOCK_KEY) else "page" if source.entry.is_empty() else "slide"
				elif held < L.DETAIL_HOLD_SECONDS:
					mode = "pull"
				else:
					mode = "cancel"
			elif pointer >= 0 and elapsed < L.DETAIL_HOLD_SECONDS:
				mode = "drag" if source.from == "skill" and absf(distance.y) <= absf(distance.x)*1.25 else "scroll"
			else: mode = "drag"
		if mode != "pending":
			reset_tap_history()
			# Moved off the slot: the release casts nothing any more.
			if source.has("charge_seconds"):
				hint.hide()
				_guard_charge(false)
		if mode == "scroll" and skill_window:
			hud.original_skill_window_gesture_scroll(int(source.skill_window_epoch),scroll_delta)
		elif mode == "scroll":
			if source.from == "inventory" and bool(source.get("source_native",false)) and hud.has_method("original_inventory_scroll_by"):
				# The original bag's rows: this transfer consumed the touch on a
				# slot, so the native list never saw the drag (only drags that
				# started between slots scrolled it).
				hud.original_inventory_scroll_by((position-previous).y)
			var bar: VScrollBar
			if source.from == "inventory" and not bool(source.get("source_native",false)): bar = hud.lineage_inventory_ui.grid_scroll.get_v_scroll_bar()
			elif source.from == "skill" and is_instance_valid(hud.skills_view): bar = hud.skills_view.cards.get_v_scroll_bar()
			elif source.from == "warehouse" and is_instance_valid(hud.transaction_view): bar = hud.transaction_view.listing.get_v_scroll_bar()
			if bar != null: bar.value -= (position-previous).y
		elif mode == "pull": _quick_pull(distance)
		elif mode == "drag": _show_drag()
		elif mode == "page":
			hint.text = "다음 페이지" if distance.x < 0 else "이전 페이지"
			hint.position = origin-Vector2(40,65)
			hint.show()
		get_viewport().set_input_as_handled()
	elif release:
		position = event.position
		var held_ms: int = _observed_held_ms()
		var moved: bool = position.distance_to(origin) > (L.TOUCH_SCROLL_DISTANCE if pointer >= 0 else L.MOUSE_DRAG_DISTANCE)
		if source.from in ["quick","inventory"]:
			# Some devices deliver only the endpoint. A missed process tick
			# must neither bypass the hold nor consume a stationary hold.
			# A charge that could not begin yet is let go of: an ordinary press.
			if mode == "pending" and source.has("charge") and not moved: held_ms = 0
			if mode == "pending" and held_ms >= _pickup_seconds() * 1000.0:
				mode = "drag"
			if mode in ["pending","pull"]: _quick_pull_at_touch_end(position)
			if mode == "slide":
				# NC quickslot groups scroll across occupied cells too. Keep
				# adjacent slides and cross-bank/stale drag endpoints inert.
				var target := _quickslot_target(position)
				var first: int = source.slot
				var across_group := target >= 0 and absi(target-first) >= 2 and target/L.QUICK_GROUP_SIZE == first/L.QUICK_GROUP_SIZE
				mode = "page" if target == -1 or (across_group and held_ms < L.TOUCH_HOLD_SECONDS * 1000.0 and hud.quickslot_index(source.visible) == first) else "cancel"
			if mode == "pending" and moved: mode = "cancel"
			if mode == "pending" and pointer >= 0 and held_ms >= L.DETAIL_HOLD_SECONDS * 1000.0:
				mode = "detail" if source.from == "inventory" else "pending" if _charge_seconds() > 0.0 else "cancel"
		elif event is InputEventScreenTouch and mode == "pending" and moved:
			var destination: int = _quickslot_target(position)
			mode = "drag" if source.from == "skill" and destination >= 0 and not source.entry.is_empty() else "cancel"
		var stationary_skill_hold: bool = skill_window and mode in ["pending", "drag"] \
			and not skill_hold_moved and position.distance_to(origin) <= L.TOUCH_SCROLL_DISTANCE \
			and held_ms >= L.DETAIL_HOLD_SECONDS * 1000.0
		if stationary_skill_hold: _tap(true)
		elif mode == "pending": _tap()
		elif mode in ["detail","drag"] and source.from == "inventory" and pointer >= 0 and position.distance_to(origin) <= L.TOUCH_SCROLL_DISTANCE*2.0 and hud.lineage_inventory_ui.has_method("open_item_info") and not _native_inventory_move():
			# A long press released where it started: the item information
			# popup (the original detail gesture; a single tap never opens it).
			hud.lineage_inventory_ui.open_item_info(str(source.id))
		elif mode == "drag": _drop()
		elif mode == "page" and absf(position.x-origin.x) >= L.QUICK_PAGE_SWIPE_DISTANCE and absf(position.x-origin.x) > absf(position.y-origin.y)*1.5:
			var group: int = int(source.visible)/L.QUICK_GROUP_SIZE
			var page: int = int(hud.get_parent()._quickslot_pages()[group])+(1 if position.x < origin.x else -1)
			hud.quickslot_edit_requested.emit("page",group,page)
		if event is InputEventScreenTouch:
			handled_touch_at = Time.get_ticks_msec()
			handled_touch_position = event.position
		_finish_gesture()
		get_viewport().set_input_as_handled()

func _quick_pull_at_touch_end(at: Vector2) -> void:
	if source.get("from") != "quick" or mode not in ["pending", "pull"]: return
	# A short swipe can arrive as a press and an end position on Android.
	# A stationary hold still belongs to the slot transfer gesture.
	if mode == "pending" and _observed_held_ms() >= L.DETAIL_HOLD_SECONDS * 1000.0:return
	_quick_pull(at - origin)

## A short vertical pull on a filled quick slot: down switches AUTO (on, or
## off again when it is on), up switches it off. Committed during the move so
## the release (or a cancel at the screen edge) cannot lose it.
func _quick_pull(delta: Vector2) -> bool:
	if source.entry.is_empty() or absf(delta.x) >= L.QUICK_SIZE*.5 or absf(delta.y) < L.AUTO_PULL_DISTANCE or absf(delta.y) <= absf(delta.x): return false
	var world: Node = hud.get_parent()
	var slot: int = int(source.slot)
	if slot >= 0 and slot < world.quickslots.size() and world.quickslots[slot] == source.entry:
		var auto_on: bool = bool(source.entry.get("auto",false))
		var request: String = "auto_off" if delta.y < 0 or auto_on else "auto_on"
		hud.quickslot_edit_requested.emit(request,slot,-1)
	mode = "pulled"
	if is_instance_valid(preview): preview.hide()
	if is_instance_valid(hint): hint.hide()
	return true

func _native_skill_gesture_is_live() -> bool:
	return hud.original_skill_window_gesture_is_live(int(source.get("skill_window_epoch",0)))

func _native_inventory_move() -> bool:
	return source.get("from")=="inventory" and source.get("source_native",false) and hud.has_method("original_inventory_move_pending") and hud.original_inventory_move_pending()

## The original bag's 일괄 용해 mode: a slot tap checks/unchecks it.
func _native_inventory_multi() -> bool:
	var controller: Variant=hud.get("original_main_ui_controller")
	return controller is Object and is_instance_valid(controller) and controller.has_method("inventory_multi_pending") and controller.inventory_multi_pending()

func _class_extras() -> Variant:
	var skills: Variant = hud.get_parent().get("original_skills")
	return skills.class_extras if skills != null else null

## Hold time of a charged cast of the pressed quick slot's skill (라그나로크),
## 0 when it has none: that slot's hold below pickup still does nothing.
func _charge_seconds() -> float:
	if source.get("from") != "quick" or str(source.entry.get("kind","")) != "skill": return 0.0
	var extras: Variant = _class_extras()
	if extras == null: return 0.0
	return extras.charge_seconds(_pressed_skill_id())

## Hold time that picks the pressed slot up. A slot held to charge waits for the
## end of its original charge (골든 플레이트, 라그나로크: 0.5 + 3 s).
func _pickup_seconds() -> float:
	if not source.has("pickup_seconds"):
		var limit: float = _class_extras().charge_limit(_pressed_skill_id()) if _charge_seconds() > 0.0 else 0.0
		source["pickup_seconds"] = maxf(L.TOUCH_HOLD_SECONDS, limit)
	return source.pickup_seconds

func _show_charge() -> void:
	if hint.visible: return
	if not source.has("charge_seconds"): source["charge_seconds"] = _charge_seconds()
	if float(source.charge_seconds) <= 0.0 or elapsed < float(source.charge_seconds): return
	hint.text = "차징 · 손을 떼면 발동"
	hint.position = origin-Vector2(60,65)
	hint.show()
	_guard_charge(true)

## 골든 플레이트 gives its holder resistances while it stays charged.
func _guard_charge(on: bool) -> void:
	var extras: Variant = _class_extras()
	if extras != null: extras.hold_charge(_pressed_skill_id() if on else "")

func _pressed_skill_id() -> String:
	return str(hud.get_parent()._skill_record(str(source.entry.get("skill_id",source.entry.get("id","")))).get("id",""))

## Milliseconds the finger is known to have been held (see down_seen_at).
func _observed_held_ms() -> int:
	return down_seen_at - pressed_at

## The finger has not travelled away from the touch-down point lately.
func _skill_finger_rests(until: int) -> bool:
	return skill_hold_extent <= SKILL_HOLD_MOVE_PX and until-skill_hold_extent_at >= SKILL_HOLD_REST_MS

## A move of the skill gesture before it is classified. The first moves after a
## stalled frame arrive before _process can see the hold, in steps of any size,
## so whether it was complete is decided here, from where the finger was. The
## stall proves no rest for a finger already on its way, whose moves may still
## have been queued: only processed frames (down_seen_at) count then. A finger
## last seen at the touch-down point counts when the stall is a whole hold.
## In an ordinary frame the hold ends where the finger was last seen: a swipe
## that left just before 0.30 s must not be given the frame it took to arrive.
func _track_skill_hold(distance: float) -> void:
	var now: int = Time.get_ticks_msec()
	var limit: float = L.DETAIL_HOLD_SECONDS*1000.0
	var stalled: bool = now-down_seen_at >= SKILL_HOLD_REST_MS
	var held: int = now-pressed_at if stalled else _observed_held_ms()
	var unseen: bool = stalled and skill_hold_extent <= SKILL_HOLD_UNSEEN_PX and now-skill_hold_extent_at >= limit
	if unseen or (held >= limit and _skill_finger_rests(down_seen_at)): skill_hold_done = true
	if distance > skill_hold_extent+SKILL_HOLD_NOISE_PX:
		skill_hold_extent = distance
		skill_hold_extent_at = now

func _mark_frame_end() -> void:
	if pointer != -2: _frame_end_at = Time.get_ticks_msec()

func _process(_delta: float) -> void:
	if pointer == -2:
		set_process(false)
		return
	# Captured at this frame's start: the finger was down at least until the
	# previous frame ended.
	down_seen_at = maxi(down_seen_at,_frame_end_at)
	_mark_frame_end.call_deferred()
	elapsed = float(_observed_held_ms())/1000.0
	var inventory_visible: bool=hud.original_inventory_is_open() if bool(source.get("source_native",false)) else hud.lineage_inventory_ui.is_visible_in_tree()
	var native_skill: bool=bool(source.get("source_skill_window",false))
	var skill_visible: bool = _native_skill_gesture_is_live() if native_skill else hud.workspace.visible and hud.active_section == "skills"
	if source.from == "inventory" and not inventory_visible or source.from == "skill" and not skill_visible:
		cancel()
		return
	if source.from == "warehouse" and (not hud.workspace.visible or hud.active_section != "warehouse" or not is_instance_valid(hud.transaction_view) or hud.transaction_view.mode.selected != 1):
		cancel()
		return
	if mode in ["pending","charge"] and source.has("charge") and elapsed>=L.DETAIL_HOLD_SECONDS and _hold_charge(): return
	if mode=="pending" and elapsed>=L.DETAIL_HOLD_SECONDS:
		if source.from in ["inventory","quick"]:
			if elapsed < _pickup_seconds():
				_show_charge()
				return
		elif native_skill:
			if source.entry.is_empty() or not _skill_finger_rests(down_seen_at):return
		elif pointer<0:return
		if float(source.get("charge_seconds",0.0)) > 0.0: _guard_charge(false)
		mode="drag"
		_show_drag()

## Closes the open original bag information popup; true when one was open.
func _close_bag_popup_for_slot_tap() -> bool:
	var ui: Variant=hud.get("original_main_ui_controller")
	if not is_instance_valid(ui) or not ui.has_method("close_item_tooltip_for_slot_tap") or not ui.item_tooltip_is_open():return false
	var bag: Control=hud.lineage_inventory_ui
	if bag.has_method("close_item_info"):bag.close_item_info()
	return ui.close_item_tooltip_for_slot_tap() or not ui.item_tooltip_is_open()

func _tap(open_skill_detail: bool = false) -> void:
	match str(source.from):
		"quick":
			var slot: int = int(source.slot)
			var world: Node = hud.get_parent()
			if slot < 0 or slot != hud.quickslot_index(int(source.visible)) or slot >= world.quickslots.size() or world.quickslots[slot] != source.entry:return
			if source.has("shown_entry") and (slot >= hud.quickslot_entries.size() or hud.quickslot_entries[slot] != source.shown_entry):return
			if not hud.pending_quickslot_binding.is_empty():
				hud._emit_quickslot_assignment(slot,str(hud.pending_quickslot_binding.kind),str(hud.pending_quickslot_binding.id))
			else:
				var extras: Variant = _class_extras()
				if extras != null: extras.held_seconds = _observed_held_ms()/1000.0
				hud.quickslot_pressed.emit(slot)
				if extras != null: extras.held_seconds = 0.0
		"inventory":
			var reference: String = str(source.id)
			var native: bool=bool(source.get("source_native",false))
			# The original bag popup lies over the bag; a slot tap under it
			# (not on its buttons, see source_main_hud.inventory_hit_at) closes
			# it and selects the slot in the same tap (user request #21). It
			# only selects: an armed marker is cleared, nothing is used.
			if native and _close_bag_popup_for_slot_tap():
				reset_tap_history()
				if hud.lineage_inventory_ui.has_method("disarm_item_action"):hud.lineage_inventory_ui.disarm_item_action()
			if _native_inventory_move() or (native and _native_inventory_multi()):
				reset_tap_history()
				hud.original_inventory_select(reference)
				return
			if not native and not hud.lineage_inventory_ui.slot_buttons.has(reference):
				reset_tap_history()
				return
			var now: int = Time.get_ticks_msec()
			var bag: Control = hud.lineage_inventory_ui
			# User list 2026-11-21 #22/#23: the first tap shows the item's name
			# and its 사용/장착/해제 marker; a tap on the same slot while that
			# marker shows uses / equips / unequips it.
			if bag.has_method("item_action_armed"):
				if bag.item_action_armed(reference):
					reset_tap_history()
					if native:hud.original_inventory_activate_selected(reference)
					else:bag._activate_selected()
					if bag.has_method("disarm_item_action"):bag.disarm_item_action()
					return
			if bag.has_method("answer_unusable_tap"):bag.answer_unusable_tap(reference)
			var activate: bool = not bag.has_method("item_action_armed") and last_tap_id == reference and now-last_tap_at <= DOUBLE_TAP_MS and position.distance_to(last_tap_position) <= 24.0 and last_tap_touch == (pointer >= 0) and bag.selected_item == reference
			if native:
				var selected: Dictionary=hud.original_inventory_select(reference)
				if not selected.get("ok",false):
					reset_tap_history()
					return
			else:hud.lineage_inventory_ui._select_item(reference)
			if bag.has_method("answer_solvent_tap"):bag.answer_solvent_tap(reference)
			if activate:
				reset_tap_history()
				if native:hud.original_inventory_activate_selected(reference)
				else:hud.lineage_inventory_ui._activate_selected()
			else:
				last_tap_id = reference
				last_tap_at = now
				last_tap_position = position
				last_tap_touch = pointer >= 0
		"warehouse":
			for i: int in range(hud.transaction_view.entries.size()):
				var entry: Dictionary = hud.transaction_view.entries[i]
				var id: String = str(entry.name)+("@@@"+str(entry.instance_id) if not str(entry.instance_id).is_empty() else "")
				if id == str(source.id):
					hud.transaction_view.listing.select(i)
					hud.transaction_view._selected(i)
					break
		"skill":
			if bool(source.get("source_skill_window",false)):
				hud.original_skill_window_gesture_tap(int(source.skill_window_epoch),str(source.id),position,open_skill_detail)
				return
			for i: int in range(hud.skills_view.filtered.size()):
				if str(hud.skills_view.filtered[i].get("id",hud.skills_view.filtered[i].name)) == str(source.id):
					hud.skills_view.cards.select(i)
					hud.skills_view.select(i)
					break

func _show_drag() -> void:
	reset_tap_history()
	suppress_click = true
	if _native_inventory_move():return
	preview.texture = source.get("texture")
	preview.material = preload("res://scripts/ui/original_ui/source_material.gd").original_default(preview.texture) if bool(source.get("source_native",false)) and preview.texture!=null else null
	preview.position = position-Vector2(31,31)+(L.TOUCH_PREVIEW_OFFSET if pointer >= 0 else Vector2(14,-14))
	preview.show()
	remove_target.visible = source.from == "quick" and not source.entry.is_empty()
	remove_target.position = Vector2(get_viewport().get_visible_rect().size.x*.5-59,get_viewport().get_visible_rect().size.y-165)
	var valid: bool = not source.entry.is_empty() and (source.from == "quick" or hud.get_parent()._quickslot_registration_error(str(source.entry.kind),_registration_reference()).is_empty())
	for index: int in range(hud.v20_quickslot_buttons.size()):
		var control: Control=_quickslot_control(index)
		if is_instance_valid(control):control.modulate = Color("c9ebff") if valid else Color("b6a39d")
	if source.from == "inventory":
		var record: Dictionary = hud.lineage_inventory_ui._find_item_record(str(source.id))
		var slot: String = hud.get_parent()._equipment_slot_for_record(record)
		for key: String in hud.lineage_side_ui.equipment_buttons:
			var compatible: bool = key == slot
			for pair: Array in [["ring1","ring2","ring3","ring4"],["earring1","earring2"],["seal1","seal2"],["bracelet","bracelet2"]]:
				if slot in pair and key in pair: compatible = true
			hud.lineage_side_ui.equipment_buttons[key].modulate = Color("b3f3c0") if compatible else Color("817d75")
	hint.text = "퀵슬롯에 놓아 등록" if source.from != "quick" else "슬롯 이동 · 아래 AUTO · 위 AUTO 해제"
	if not valid: hint.text = "등록할 수 없는 항목"
	if source.from == "inventory": hint.text = "장비칸: 장착 · 퀵슬롯: 등록 · 바닥: 내려놓기"
	if source.from == "warehouse":
		hint.text = "가방에 놓아 찾기"
		for index: int in range(hud.v20_quickslot_buttons.size()):
			var control: Control=_quickslot_control(index)
			if is_instance_valid(control):control.modulate=Color("b6a39d")
	hint.position = preview.position+Vector2(-40,-22)
	hint.show()

func _registration_reference() -> String:
	return str(source.id) if source.from=="inventory" else str(source.entry.id)

func _quickslot_target(at: Vector2) -> int:
	if hud.has_method("original_source_pointer_capture_blocked") and hud.original_source_pointer_capture_blocked(at): return -1
	for i: int in range(hud.v20_quickslot_buttons.size()):
		var control: Control = _quickslot_control(i)
		if not inside(control,at): continue
		if control != hud.v20_quickslot_buttons[i] and hud.has_method("original_quickslot_hit_at"):
			# Native hit testing checks page clipping and the entry that was
			# actually shown. Never write through a stale page to a new one.
			return int(hud.original_quickslot_hit_at(at).get("slot",-2))
		return hud.quickslot_index(i)
	return -1

func _drop() -> void:
	var world: Node = hud.get_parent()
	if _native_inventory_move():
		var target: Dictionary=hud.original_inventory_hit_at(position)
		if not target.is_empty():hud.original_inventory_select(str(target.reference))
		return
	if source.from == "warehouse":
		if is_instance_valid(hud.transaction_view) and hud.active_section == "warehouse" and inside(hud.lineage_inventory_ui.inventory_panel,position):
			hud.transaction_view.request_withdraw(str(source.id))
		return
	# Revalidate the identity after all game ticks that occurred during the drag.
	if bool(source.get("source_skill_window",false)):
		if not _native_skill_gesture_is_live() or not hud.original_skill_window_hit_at(position).is_empty():return
		var exact: Dictionary=world._skill_record(str(source.id))
		if exact.is_empty() or str(exact.get("id",exact.get("name","")))!=str(source.id):return
	if source.from == "quick":
		var slot: int = int(source.slot)
		if slot < 0 or slot >= world.quickslots.size() or slot != hud.quickslot_index(int(source.visible)) or world.quickslots[slot] != source.entry: return
	if source.from == "inventory" and source.get("source_native",false) and _native_inventory_multi(): return
	if source.from == "quick" and inside(remove_target,position):
		hud.quickslot_edit_requested.emit("clear",int(source.slot),-1)
		return
	if source.from == "quick":
		var delta: Vector2 = position-origin
		if absf(delta.x) < L.QUICK_SIZE*.5 and absf(delta.y) >= L.AUTO_DISTANCE:
			hud.quickslot_edit_requested.emit("auto_on" if delta.y > 0 else "auto_off",int(source.slot),-1)
			return
	if hud.has_method("original_inventory_hit_at"):
		var native_target: Dictionary=hud.original_inventory_hit_at(position)
		if not native_target.is_empty():
			if source.from=="inventory":hud.lineage_inventory_ui.move_inventory_before(str(source.id),str(native_target.reference))
			return
	# Source chrome owns its pixels/hit region. Never assign an underlying
	# quickslot or drop an item into the world through the original window.
	if hud.has_method("original_source_pointer_capture_blocked") and hud.original_source_pointer_capture_blocked(position):return
	var destination: int = _quickslot_target(position)
	if destination == -2: return # a stale native slot also blocks floor drops
	if destination >= 0:
		if source.from == "quick":
			if destination != int(source.slot): hud.quickslot_edit_requested.emit("swap",int(source.slot),destination)
		elif not source.entry.is_empty(): hud.quickslot_assignment_requested.emit(destination,str(source.entry.kind),_registration_reference())
		return
	if source.from == "inventory":
		var bag: Control = hud.lineage_inventory_ui
		for key: String in hud.lineage_side_ui.equipment_buttons:
			if inside(hud.lineage_side_ui.equipment_buttons[key],position):
				world._equip_reference_in_slot(str(source.id),key)
				return
		if is_instance_valid(hud.transaction_view) and hud.active_section in ["warehouse","sell"] and inside(hud.transaction_view,position):
			hud.transaction_view.request_drop(str(source.id))
			return
		for id: String in bag.slot_buttons:
			if inside(bag.slot_buttons[id],position):
				bag.reorder(str(source.id),id)
				return
		if not hud.blocks_world_input(position):
			world.request_inventory_ground_drop(str(source.id), preload("res://scripts/maps/world_coordinates.gd").screen_to_world(get_viewport(),position))
	# Other UI releases cancel; they never destroy or discard inventory items.

func cancel() -> void:
	reset_tap_history()
	_finish_gesture()

func _finish_gesture() -> void:
	var had_capture: bool = pointer != -2
	set_process(false)
	pointer = -2
	if mode == "charge": source.charge.drop_charge()
	if float(source.get("charge_seconds",0.0)) > 0.0: _guard_charge(false)
	source.clear()
	mode = ""
	skill_hold_moved = false
	suppress_click = false
	if is_instance_valid(preview): preview.hide()
	if is_instance_valid(preview): preview.material=null
	if is_instance_valid(hint): hint.hide()
	if is_instance_valid(remove_target): remove_target.hide()
	if hud != null:
		for index: int in range(hud.v20_quickslot_buttons.size()):
			var control: Control=_quickslot_control(index)
			if is_instance_valid(control):control.modulate=Color.WHITE
		for button: Button in hud.lineage_side_ui.equipment_buttons.values(): button.modulate = Color.WHITE
	if had_capture:capture_finished.emit()

func _inventory_gesture_frame() -> Control:
	if bool(source.get("source_native",false)):
		var native: Control=hud.original_inventory_gesture_bounds()
		if is_instance_valid(native):return native
	var bag: Control=hud.lineage_inventory_ui
	return bag.gesture_bounds() if bag.has_method("gesture_bounds") else bag.inventory_panel
