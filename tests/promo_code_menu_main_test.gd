extends "res://tests/source_full_menu_shell_main_test.gd"

const PROMO = preload("res://scripts/promo/promo_codes.gd")


func run() -> void:
	root.size = Vector2i(2048, 919)
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.save_timer = -100000
	var original := not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	ck(not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch"), "Android-style touch input without mouse synthesis")
	if ck(QA.enter_game(world), "actual Main entered"):
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		await frames()
		await _coupon_menu(world, original)
	world.queue_free()
	await frames()
	print("PROMO_CODE_MENU_MAIN_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "original": original}, original, "coupon entry through the original menu")))
	quit(0 if failures.is_empty() else 1)


func _open_coupon_menu(hud: Node, original: bool) -> bool:
	var controller: Node = hud.original_main_ui_controller
	if original and not ck(is_instance_valid(controller), "installed original menu controller"): return false
	var menu: Control = area(controller._menu_scene, TOP.ALL) if original else hud.find_child("Shortcut_menu", true, false)
	if not await tap(menu): return false
	if not ck(hud.active_section == "menu", "HUD opens 전체 메뉴"): return false
	if original:
		# The original menu has no 쿠폰 코드 tile: 설정 > 정보 holds the coupon
		# field (renewal_hud.ORIGINAL_ROUTE_TILES, user decision 2026-12-22).
		ck(hud.menu_page.find_child("MenuTile_promo_code", true, false) == null, "no coupon tile beside 설정 > 정보")
		var settings: Control = hud.menu_page.find_child("MenuTile_settings", true, false)
		if not ck(is_instance_valid(settings), "설정 tile in the full menu"): return false
		await frames()
		hud.menu_scroll_view.ensure_control_visible(settings)
		await frames()
		if not await tap(settings): return false
		var options: RefCounted = controller.feature_window("options")
		if not ck(is_instance_valid(options) and options.is_open(), "설정 opens Option_All"): return false
		if not await tap(_option_button(options, "Nd_TabMenu/" + str(preload("res://scripts/ui/original_ui/source_main_option_window.gd").TABS["info"][1]))): return false
		return ck(options.tab == "info", "정보 tab opens by touch")
	var tile: Control = hud.menu_page.find_child("MenuTile_promo_code", true, false)
	if not ck(is_instance_valid(tile), "coupon tile in the full menu"): return false
	await frames()
	hud.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile): return false
	return ck(hud.active_section == "promo_code", "coupon tile opens the coupon route")


func _coupon_menu(world: Node, original: bool) -> void:
	var hud: Node = world.hud
	if not await _open_coupon_menu(hud, original): return
	var options: RefCounted
	var editor: LineEdit
	var submit: Control
	var close: Control
	if original:
		options = hud.original_main_ui_controller.feature_window("options")
		if not ck(is_instance_valid(options) and options.is_open() and options.tab == "info",
				"original Option_All opens on 정보"): return
		editor = options._coupon_editor
		ck(editor.get_theme_color("font_color").is_equal_approx(Color8(239,180,53)), "the coupon field writes in the colour Option_Tab_Info gives it")
		submit = _option_button(options, "Coupon/Btn_Confirm")
		close = _option_button(options, "Nd_TopMenu/Btn_Close")
	else:
		editor = hud.workspace.find_child("PromoCodeInput", true, false)
		submit = hud.workspace.find_child("PromoCodeRedeem", true, false)
		close = hud.workspace.find_child("CloseWindow", true, false)
	if not ck(is_instance_valid(editor) and editor.is_visible_in_tree(), "the coupon editor is attached to the visible screen"): return
	if not await tap(editor): return
	if not ck(editor.has_focus() and editor.is_editing() and editor.virtual_keyboard_enabled
			and editor.virtual_keyboard_show_on_focus,
			"tapping grants focus and starts native editing with the virtual keyboard enabled"): return

	var gold: int = world.gold
	var diamonds: int = int(world.inventory.get(PROMO.DIAMOND_ITEM, 0))
	_type_digits("112")
	ck(editor.text == "112", "keystrokes reach the focused coupon field")
	if not await tap(submit): return
	var status: Label = hud.message_label if original else hud.workspace.find_child("PromoCodeStatus", true, false)
	ck(status.text.contains("올바르지 않은 코드") and editor.text == "112"
		and world.gold == gold and int(world.inventory.get(PROMO.DIAMOND_ITEM, 0)) == diamonds,
		"confirm rejects invalid input while the coupon field has focus")

	if not await tap(editor): return
	_key(KEY_ENTER)
	await frames()
	ck(status.text.contains("올바르지 않은 코드") and editor.text == "112"
		and world.gold == gold and int(world.inventory.get(PROMO.DIAMOND_ITEM, 0)) == diamonds,
		"keyboard submit rejects invalid input without a payout")

	if original:
		if not await tap(editor) or not await tap(_option_button(options, "Nd_TabMenu/Btn_Sound_Off")): return
		ck(options.tab == "sound" and not editor.is_visible_in_tree() and not editor.has_focus(),
			"switching tabs while editing releases the coupon field")
		if not await tap(_option_button(options, "Nd_TabMenu/Btn_Info_Off")): return
		if not ck(options.tab == "info" and options.coupon_editor() == editor and editor.text == "112",
				"returning to the info tab restores the same field and draft"): return
		submit = _option_button(options, "Coupon/Btn_Confirm")
		close = _option_button(options, "Nd_TopMenu/Btn_Close")

	if not await tap(editor): return
	_key(KEY_END)
	_key(KEY_BACKSPACE)
	_type_digits("1")
	ck(editor.text == "111", "an invalid entry can be corrected in place")
	_key(KEY_ENTER)
	await frames()
	ck(editor.text.is_empty() and world.gold == gold + 1_000_000
		and int(world.inventory.get(PROMO.DIAMOND_ITEM, 0)) == diamonds + 10_000,
		"keyboard submit pays exactly once and clears the accepted entry")

	if not await tap(editor): return
	_type_digits("111")
	if not await tap(submit): return
	ck(editor.text.is_empty() and world.gold == gold + 2_000_000
		and int(world.inventory.get(PROMO.DIAMOND_ITEM, 0)) == diamonds + 20_000,
		"touch confirm pays the next valid entry exactly once")

	if original:
		# U+0378 is unassigned and has no glyph in the original coupon font.
		if not await tap(editor): return
		_key(KEY_NONE, 0x0378)
		await frames()
		ck(options.coupon_editor() == editor and editor.is_visible_in_tree() and editor.text.is_empty()
			and status.text.contains("올바르지 않은 코드"), "unsupported input is rejected without hiding the field")

	if not await tap(editor) or not await tap(close): return
	ck(not editor.has_focus() if is_instance_valid(editor) else true, "close releases the keyboard focus")
	ck(not options.is_open() if original else not hud.workspace.visible, "the popup closes even while its editor has focus")
	if original and await _open_coupon_menu(hud, true):
		var reopened: LineEdit = options.coupon_editor()
		if await tap(reopened):
			ck(reopened.has_focus() and reopened.text.is_empty(), "reopening starts a fresh editor before Main teardown")


func _option_button(options: RefCounted, suffix: String) -> Control:
	var located: Dictionary = options._locate(options._scene, options._out, suffix)
	return area(located.player, int(located.offset)) if located.get("ok", false) else null


func _type_digits(value: String) -> void:
	for i: int in value.length(): _key(value.unicode_at(i), value.unicode_at(i))


func _key(keycode: Key, codepoint: int = 0) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.unicode = codepoint
		event.pressed = pressed
		root.push_input(event, true)
