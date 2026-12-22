extends SceneTree
## 해제 of a worn 변신 / 마법인형 / 성물 named no card ("변신 장착: ", log
## "변신 적용 · "). It says the client's own words (UITextData_Korean 변신 해제
## / 소환 해제); with nothing worn it says so and saves nothing. Actual Main
## at 2000x897. Without the pack the World owner is driven through the HUD
## signal every card window emits; with it, owned original cards are worn and
## released by touch on the 해제 button of the original 빠른 변신 / 빠른 소환
## windows, and equipping still names the card.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const RELEASED: Dictionary = {"변신":"변신 해제", "마법인형":"소환 해제", "성물":"소환 해제"}
const NONE: Dictionary = {"변신":"변신 중이 아닙니다", "마법인형":"소환 중이 아닙니다", "성물":"소환 중이 아닙니다"}
const QUICK: Dictionary = {"변신":["quick_change523","quick_change"], "마법인형":["quick_summon523","quick_summon"]}
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CARD_RELEASE_MESSAGE_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	await frames(6)
	if check(QA.enter_game(world), "character ready"):
		world.save_timer = -100000
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		for category: String in RELEASED: await release(category, {"name":"시험 카드"}, false)
		if PRESENCE.definitions() and is_instance_valid(hud.original_main_ui_controller):
			pack_ran = true
			for category: String in QUICK: await original(category)
	print("CARD_RELEASE_MESSAGE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, pack_ran, "해제 by touch in the original quick card windows")))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func message() -> String: return str(hud.message_label.text)

func release(category: String, worn: Dictionary, touch: bool) -> void:
	world.equipped_catalog[category] = worn
	world._invalidate_equipment_static()
	hud.message_label.text = ""
	await press_release(category, touch)
	check(message() == RELEASED[category], "%s 해제 says \"%s\": \"%s\"" % [category, RELEASED[category], message()])
	check((world.equipped_catalog[category] as Dictionary).is_empty(), category + " is no longer worn")
	hud.message_label.text = ""
	await press_release(category, touch)
	check(message() == NONE[category], "%s 해제 with nothing worn says why: \"%s\"" % [category, message()])

func press_release(category: String, touch: bool) -> void:
	if not touch:
		hud.catalog_equip_requested.emit(category, {})
		return
	var button: Control = release_button(hud)
	if not check(button != null, category + " has a live 해제 button"): return
	var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 2
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames()

func release_button(node: Node) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var button: Variant = node.get_meta("source_button")
		if is_instance_valid(button) and button._activation.is_valid() and str(button._activation.get_method()) == "_unequip" and button._input_available(): return button._input_area
	for child: Node in node.get_children():
		var found: Control = release_button(child)
		if found != null: return found
	return null

func original(category: String) -> void:
	var card: Dictionary = {}
	for row: Dictionary in world.catalog_db[category]:
		if row.get("source_snapshot") == "patch523" and str(row.get("grade", "")) == "일반":
			card = row
			break
	if not check(not card.is_empty(), "an original %s card" % category): return
	world.card_draw_fusion.owned[category][CARDS.card_id(card)] = true
	world._update_hud()
	check(world._select_catalog_card(category, card) and message() == "%s 장착: %s" % [category, str(card.name)], "%s equipping still names the card: %s" % [category, message()])
	var worn: Dictionary = world.equipped_catalog[category]
	hud._navigate(QUICK[category][0])
	await frames(8)
	var window: RefCounted = hud.original_main_ui_controller.feature_window(QUICK[category][1])
	if check(window != null and window.is_open(), "the original quick window opens"):
		await release(category, worn, true)
	hud._close_workspace()
	await frames()
