extends SceneTree
## The pack-free HUD and windows: they fit every window size, answer touches
## and draw no picture of our own. Rewritten 2026-12-23; assertions that left:
##  - bag swipe / tap / ownership: source_inventory_touch_scroll_test, source_inventory_controls_main_test
##  - QA grant tools: release_playtest_grants_removed_main_test, item_sell_touch_main_test
##  - choosing a scroll and its target: source_bag_detail_entry_main_test
##  - card options in the catalog detail: original_ui_change_window_test (every option row of the
##    original detail); without the pack there are no cards to show
##  - AUTO by touch: auto_original_action_art_main_test, source_full_menu_shell_main_test
## The original windows have their own layout tests, so this runs without them.
const QA = preload("res://tests/qa_class_selection.gd")
const FIXTURE = preload("res://tests/support/original_item_fixture.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const PAD = preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const Dialog = preload("res://scripts/ui/renewal_dialog.gd")
const SIZES: Array[Vector2i] = [Vector2i(1280,720),Vector2i(960,540),Vector2i(854,480),Vector2i(720,720),Vector2i(2400,1080)]
var checks: int = 0
var failures: Array[String] = []
var world: Node
var hud: Node

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		failures.append(why)
		print("UI_FIDELITY FAIL: ",why)
	return ok

func frames(count: int = 3) -> void:
	for index: int in count: await process_frame

func point(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func tap(at: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 7; event.position = at; event.pressed = down
		root.push_input(event,true)
		await process_frame
	await frames(2)

## The control's far corner in window pixels.
func corner(control: Control) -> Vector2:
	return root.get_final_transform()*control.get_global_transform_with_canvas()*control.size

func inside(control: Control, extent: Vector2i) -> bool:
	var first: Vector2 = root.get_final_transform()*control.get_global_transform_with_canvas()*Vector2.ZERO
	var last: Vector2 = corner(control)
	return first.x >= -1 and first.y >= -1 and last.x <= extent.x+1 and last.y <= extent.y+1

func _run() -> void:
	root.size = SIZES[0]
	for key: String in ["inventory","skills","settings","attack","close","lock"]:
		check(UI.icon(key) == null,"no self-drawn or old service icon: "+key)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await frames(8)
	if check(QA.enter_game(world),"class selection completes"):
		world.save_timer = -10000
		world.set_process(false)
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		hud = world.hud
		await _hud_checks()
		if not is_instance_valid(hud.original_main_ui_controller): await _own_windows()
		await _dialog()
	world.queue_free()
	await frames(2)
	print("UI_FIDELITY_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _hud_checks() -> void:
	check(hud.lineage_side_ui.equipment_stage != null and hud.lineage_side_ui.equipment_buttons.size() == world.EQUIPMENT_SLOT_ORDER.size() and world.EQUIPMENT_SLOT_ORDER.all(func(slot: String) -> bool: return hud.lineage_side_ui.equipment_buttons.has(slot)),"every worn slot has a target: %d of %d" % [hud.lineage_side_ui.equipment_buttons.size(),world.EQUIPMENT_SLOT_ORDER.size()])
	check(hud.v20_layer.get_node_or_null("QuestTracker") == null,"the removed quest tracker stays gone")
	var count: Array[int] = [0]
	hud.attack_pressed.connect(func() -> void: count[0] += 1)
	var controller: Variant = hud.original_main_ui_controller
	var attack: Control = hud.get_node("Root/RightControls/AttackButton")
	if is_instance_valid(controller) and is_instance_valid(controller._combat_scene):
		attack = controller._combat_scene.source_nodes[int(PAD.ROOTS[PAD.PAD].attack)].get_meta("source_button")._input_area
	await tap(point(attack))
	check(count[0] == 1,"one touch on the attack button attacks once (%d)" % count[0])

func _own_windows() -> void:
	FIXTURE.install(world)

	for extent: Vector2i in SIZES:
		root.size = extent
		await frames(2)
		hud._fit_hud()
		check(inside(hud.get_node("Root/RightControls/AttackButton"),extent),"the attack button stays in the window "+str(extent))
		hud.open_skills()
		await frames()
		check(inside(hud.workspace,extent),"the window fits "+str(extent))
		check((root.get_final_transform()*hud.workspace.get_global_transform_with_canvas()).get_scale().x >= .99,"its text is not shrunk "+str(extent))
		var cards: ItemList = hud.skills_view.cards
		var browser: Control = cards.get_parent().get_parent()
		if hud.workspace.content.size.x < 660:
			check(browser.tabs.visible and cards.is_visible_in_tree(),"compact skills start on the list "+str(extent))
			browser.detail_active = true; browser.reflow()
			check(not cards.is_visible_in_tree() and browser.details.is_visible_in_tree(),"compact skill detail "+str(extent))
			browser.detail_active = false; browser.reflow()
			check(cards.is_visible_in_tree(),"compact skills return to the list "+str(extent))
		hud.open_macro_info()
		await frames()
		var status: Label = hud.workspace.find_child("AutoStatusTitle",true,false)
		check(status != null and status.size.y < 40,"the AUTO status stays on one line "+str(extent))
		var toggle: Button = hud.workspace.find_child("AutoSettingToggle",true,false)
		check(toggle != null and toggle.get_global_rect().end.y <= hud.workspace.content.get_global_rect().end.y,"the AUTO switch needs no scrolling "+str(extent))
	root.size = SIZES[0]
	await frames()
	hud._close_workspace()

func _dialog() -> void:
	var modal := Dialog.new()
	modal.title_text = "저장된 게임 불러오기"
	modal.message_text = "현재 미저장 진행도가 사라질 수 있습니다. 저장본을 불러올까요?"
	var answers: Array[String] = []
	modal.confirmed.connect(func() -> void: answers.append("confirmed"))
	modal.canceled.connect(func() -> void: answers.append("canceled"))
	hud.get_node("Root").add_child(modal)
	for extent: Vector2i in [SIZES[0],SIZES[2],SIZES[3]]:
		root.size = extent
		await frames()
		check(inside(modal.card,extent),"the confirmation stays on screen "+str(extent))
		var last: Vector2 = corner(modal.card)
		var shown: Array[Node] = modal.card.find_children("*","Button",true,false).filter(func(node: Node) -> bool: return node.is_visible_in_tree() and corner(node).x <= last.x and corner(node).y <= last.y)
		check(shown.size() == 2,"취소 and 확인 are inside the card "+str(extent))
	root.size = SIZES[0]
	await frames()
	var auto: bool = world.player.auto_enabled
	await tap(point(hud.v20_auto_button))
	check(world.player.auto_enabled == auto and is_instance_valid(modal),"the open confirmation keeps touches from the HUD")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE; escape.pressed = true
	root.push_input(escape,true)
	await frames(2)
	check(not is_instance_valid(modal) and answers == ["canceled"],"Escape cancels it without confirming")
