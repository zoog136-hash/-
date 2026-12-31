extends RefCounted
## The phone's back button and Escape: one press closes the top layer.
## A back press (NOTIFICATION_WM_GO_BACK_REQUEST) becomes one Escape key press,
## so both take the same path: dialogs, drags and reveals answer Escape in
## their own _input, everything else in renewal_hud's _unhandled_key_input,
## which calls `step` first and `quit_prompt` when nothing was left to close.
## The loading screen turns the engine's own quit-on-back off for every screen.
const MAP_LOADING = preload("res://scripts/boot/dungeon_loading.gd")
## Original 523 UITextData_Korean 21062 and 11752.
const QUIT_TITLE := "종료"
const QUIT_TEXT := "게임을 종료 하시겠습니까?"
const BOOT_GROUP := "twilight_loading"
const PROMPT_META := &"twilight_quit_prompt"
## Open windows of the original HUD controller besides its feature windows.
const WINDOWS: Array[String] = ["enchant","refine","production","store","shop","storage","domination","skill","change","dungeon","teleport","clan","quest","stat_detail","emblem","death"]
static var _app_paused: bool = false

## A screen's _notification forwards here; `node` must be the one screen that
## owns the press (the game's HUD or the character list).
static func notified(node: Node, what: int) -> void:
	match what:
		Node.NOTIFICATION_APPLICATION_PAUSED: _app_paused = true
		Node.NOTIFICATION_APPLICATION_RESUMED: _app_paused = false
		# The tree takes no new children while it passes a notification on.
		Node.NOTIFICATION_WM_GO_BACK_REQUEST: _request.call_deferred(node)

static func _request(node: Node) -> void:
	if _app_paused or not is_instance_valid(node) or not node.is_inside_tree() or node.get_tree().paused or booting(node): return
	var viewport: Viewport = node.get_viewport()
	if _leave_field(viewport): return
	press_escape(viewport)

static func booting(node: Node) -> bool:
	return node.get_tree().get_first_node_in_group(BOOT_GROUP) != null

## A text field being typed in loses its focus first (never submitted). With
## the phone's keyboard already put away the field counts as left.
static func _leave_field(viewport: Viewport) -> bool:
	var field: Control = viewport.gui_get_focus_owner()
	if not (field is LineEdit or field is TextEdit): return false
	var typing: bool = not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) or DisplayServer.virtual_keyboard_get_height() > 0
	field.release_focus()
	return typing

static func press_escape(viewport: Viewport) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = pressed
		viewport.push_input(event,true)

static func is_press(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE

## --- In the game ------------------------------------------------------------

## True when the press is used up here: it is refused, or an inner layer or a
## window with its own way back took it. False leaves it to the HUD's chain.
static func step(hud: Node) -> bool:
	var world: Node = hud.get_parent()
	if world.get("returning_to_character_lobby") == true or MAP_LOADING.busy(world): return true
	if world.get("_boot_overlay_active") == true and world.get("_boot_loading_finished") != true: return true
	if hud.get("class_picker_initial") == true:
		quit_prompt(hud)
		return true
	var ui: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(ui): return false
	if _popup(ui): return true
	if _page_popup(hud): return true
	var open: Array[Dictionary] = open_windows(ui)
	if open.is_empty(): return false
	var top: Dictionary = open[0]
	if refuses(top.key,top.window): return true
	if _inner(ui,top.key,top.window): return true
	if not top.feature: return false
	match str(top.key):
		"card_gacha_result","fusion_result": _run(ui,top.window._next)
		"guardian_enchant","guardian_find": _run(ui,top.window._back)
		"awakening_result","option_awakening": return false
		_:
			# A page opened from a workspace screen goes back to that screen.
			var paged: bool = is_instance_valid(hud.get("workspace")) and hud.workspace.visible
			if paged and open.size() == 1: return false
			_run(ui,top.window._close_requested)
	return true

static func _run(ui: Node, close: Callable) -> bool:
	ui._cancel_native_buttons()
	close.call()
	return true

## Every open original window except the bag, the top one first.
static func open_windows(ui: Node) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for key: String in ui._feature_windows:
		if ui._feature_windows[key].is_open(): found.append({"key":key,"window":ui._feature_windows[key],"feature":true})
	for key: String in WINDOWS:
		var window: Variant = ui.get("_%s_window" % key)
		if window != null and window.is_open(): found.append({"key":key,"window":window,"feature":false})
	for row: Dictionary in found:
		var scene: Variant = row.window.get("_scene")
		var shown: bool = is_instance_valid(scene) and scene is CanvasItem
		row["z"] = (scene as CanvasItem).z_index if shown else 0
		row["at"] = (scene as Node).get_index() if shown else -1
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.z > b.z or (a.z == b.z and a.at > b.at))
	return found

## Work or a result that a press must neither stop nor hide.
static func refuses(key: String, window: RefCounted) -> bool:
	match key:
		"enchant": return window.running() or window.is_presenting()
		"production": return not window._progress.is_empty()
		"teleport": return window._travel_pending
		"skill_cards": return window._fusion_opening
		"card_gacha_result": return not window._pending_faces.is_empty()
		"refine":
			if window.chaos != null: return window.chaos.roulette != null and not window.chaos.roulette.settled()
			return window.outcome_input_scene() != null and not window._roulette.settled()
	return false

## Small popups the controller opens over any window.
static func _popup(ui: Node) -> bool:
	if ui.item_tooltip_is_open() and ui._item_tooltip.drop_info_is_open(): return _run(ui,ui._item_tooltip.drop_info.close)
	if ui.item_tooltip_is_open(): return _run(ui,ui._item_tooltip._close_pressed)
	if ui.drop_confirm_is_open(): return _run(ui,ui._drop_popup._close_requested)
	if ui.dissolve_confirm_is_open(): return _run(ui,ui._dissolve_popup._close_requested)
	if ui.acquisition_is_open(): return _run(ui,ui._acquisition_popup._close_requested)
	return ui.close_probability_popup()

## A popup a workspace page opened over itself (요정 숲·영지 활동's
## landmark story), closed before the page.
static func _page_popup(hud: Node) -> bool:
	var workspace: Variant = hud.get("workspace")
	if not is_instance_valid(workspace) or not (workspace as CanvasItem).visible: return false
	var page: Node = (workspace as Node).find_child("Content523Panel", true, false)
	return page != null and page.has_method("close_popup") and bool(page.call("close_popup"))

## The popup, keypad or sub-page of the top window, closed by its own handler.
static func _inner(ui: Node, key: String, window: RefCounted) -> bool:
	var help: Variant = window.get("_help_box")
	if help != null and help.is_open(): return _run(ui,help.close)
	var close: Callable = Callable()
	match key:
		"half_elixir","stat_points":
			if not window._take.is_empty(): close = window._close_take
			elif window.crafts_in_place(): close = window._leave_recipe
		"titles": if window._popup: close = window._close_popup
		"trade","card_dispatch","doll_explore","holy_altar","card_change":
			if not str(window.popup).is_empty(): close = window._close_popup
		"pvp_book": close = window.top_popup_close()
		"siege": if window.page == "proclaim": close = window._back
		"guardians": if not str(window.info).is_empty(): close = window._close_info
		"schedule": if window._report_open: close = window._close_requested
		"memory_places": if window._destination >= 0: close = window._cancel_order
		"options":
			if not str(window._help).is_empty(): close = window._help_closed
			elif not str(window._popup).is_empty(): close = window._choice_pressed.bind(str(window._popup))
		"item_book":
			if window.search_is_open(): close = window._close_search
			elif is_instance_valid(window._filter_panel): close = window._close_effect_filter
			elif window._choosing_replacement: close = window._close_replacement
			elif not window._selected_slot.is_empty(): close = window._close_item_detail
			elif not str(window._effect_focus).is_empty(): close = window._close_effect_detail
		"card_collection":
			if window._picker != null and window._picker.is_open(): close = window._picker._discard
			elif window.search_is_open(): close = window._close_keypad
		"gacha_craft":
			if window.result_window != null and window.result_window.is_open():
				# As a tap: the first shows the result at rest, the next closes it.
				close = window.result_window._close_requested if window.result_window.is_held() else window.result_window._settle
			elif window.help_is_open(): close = window._toggle_help
		"skill_cards": if window._fusion_opened: close = window._dismiss_fusion
		"enchant": if window.confirming(): close = window._confirm_cancel
		"refine":
			if window.chaos != null and window.chaos.roulette != null: close = window.chaos._finish_roulette
			elif window.outcome_input_scene() != null: close = window._confirm_outcome
		"store": if window.calculator.is_open(): close = window.calculator.cancel
		"shop":
			if window.calculator.is_open(): close = window.calculator.cancel
			# 상품 상세 over the shop's cards (null until its first use).
			elif window.detail != null and window.detail.is_open(): close = window.detail._close_requested
		"storage": if window.calculator.is_open(): close = window.calculator.cancel
		"dungeon": if window.time_open: close = window._close_time
		"quest": if window.returns(): close = window._close_requested
		"clan": if window.donate_is_open(): close = window._close_donate
		"domination":
			if is_instance_valid(window._help): close = window._close_help
			elif is_instance_valid(window._popup) and not window._popup.is_queued_for_deletion(): close = window._close_chances
			elif window._choosing >= 0: close = window._stone_tapped.bind(window._choosing)
		"change": if window.popup_is_open(): close = window._close_popups
	return _run(ui,close) if close.is_valid() else false

## --- Quit prompt ------------------------------------------------------------

## Nothing is left to close: ask. The box is the HUD's usual one (the original
## Common_MessageBox when the pack has it); another press on it is 취소.
static func quit_prompt(hud: Node) -> void:
	var ui: Variant = hud.get("original_main_ui_controller")
	# 오림의 흔적's skill choice has no closing button and comes back only with
	# the run's next change: it stays until a skill is chosen.
	if is_instance_valid(ui) and ui.has_method("orim_skill_choice_is_open") and ui.orim_skill_choice_is_open(): return
	if hud.get_node("Root").get_node_or_null("TwilightConfirmation") != null: return
	var accept := func(_count: int) -> void: quit(hud.get_tree())
	var dialog: Control = hud.original_review(QUIT_TITLE,QUIT_TEXT,accept)
	if dialog == null: dialog = hud._local_review(QUIT_TITLE,QUIT_TEXT,"확인",accept,0)
	hud.set_meta(PROMPT_META,dialog)

static func quit_prompt_is_open(hud: Node) -> bool:
	var dialog: Variant = hud.get_meta(PROMPT_META) if hud.has_meta(PROMPT_META) else null
	return is_instance_valid(dialog) and not dialog.is_queued_for_deletion()

## The character died: the death window takes the screen.
static func close_quit_prompt(hud: Node) -> void:
	if quit_prompt_is_open(hud): hud.get_meta(PROMPT_META).dismiss()

## The same prompt on a screen without the game's HUD (title, character list).
static func plain_quit_prompt(host: Control) -> Control:
	var dialog: Control = load("res://scripts/ui/renewal_confirmation.gd").new()
	host.add_child(dialog)
	dialog.configure(QUIT_TITLE,QUIT_TEXT,"확인",func(_count: int) -> void: quit(host.get_tree()))
	return dialog

## What closing the game's window does: every node hears the close request (the
## World saves there), then the tree quits because it accepts the request.
static func quit(tree: SceneTree) -> void:
	tree.root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	tree.root.close_requested.emit()
