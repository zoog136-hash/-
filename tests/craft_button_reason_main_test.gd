extends SceneTree
## 제 작 pressed without the materials did nothing: no confirmation, no
## message. Drawn disabled is a look, so the tap answers with the client's own
## line (UIErrorTextData_Korean 30808 "재료가 부족합니다.") and the first short
## material, or the quote's own reason when the materials are there (아데나).
## Actual Main with the original pack at 2000x897, by touch in the original
## 제작 window; nothing is spent, and with everything held the button opens
## the confirmation as before. The box names the 아데나 it takes and, under it,
## what is left of the wallet, as long as it is open; what a failure takes is on
## its first page for every recipe. Without the pack: skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const RECIPE := "patch523:1002"
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const CRAFT = preload("res://scripts/ui/renewal_crafting.gd")
var world: Node
var hud: Node
var window: RefCounted
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRAFT_BUTTON_REASON_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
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
			if is_instance_valid(hud.original_main_ui_controller):
				pack_ran = true
				await original()
		world.queue_free()
		await frames()
	print("CRAFT_BUTTON_REASON_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "제 작 by touch in the original 제작 window")))
	quit(0 if failures.is_empty() else 1)

func button(node: Node) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == "_craft_requested" and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(child)
		if found != null: return found
	return null

func press() -> String:
	hud.message_label.text = ""
	var target: Control = button(hud)
	if not check(target != null, "제 작 takes a touch"): return ""
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames()
	return str(hud.message_label.text)

func confirming() -> bool: return hud.get_node("Root").get_node_or_null("TwilightConfirmation") != null

func original() -> void:
	hud.open_crafting()
	await frames(8)
	window = hud.original_main_ui_controller._production_window
	if not check(window != null and window.is_open(), "the original 제작 window opens"): return
	window._select(RECIPE)
	await frames()
	var gold: int = world.gold
	var bag: Dictionary = world.inventory.duplicate(true)
	var said: String = await press()
	check(said.begins_with("재료가 부족합니다.") and said.contains("보유 0 / 필요 "), "a short material is named: \"%s\"" % said)
	check(not confirming() and world.gold == gold and world.inventory == bag, "nothing is asked or spent")
	var grants: Array = []
	for row: Dictionary in window._material_rows(world, world._craft_quote(RECIPE, 1)):
		var id: int = int(str(row.get("source_id", "")).get_slice(":", 2))
		if id > 0: grants.append({"item_class_id":id, "amount":int(row.required), "bless_raw":1, "enchant":0})
	if not check(grants.size() == 3 and INV.commit(world, grants, {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "the 3 materials are held: %s" % [grants]): return
	var cost: int = int(world._craft_quote(RECIPE, 1).get("cost", 0))
	world.gold = 0
	window.refresh()
	await frames()
	if cost > 0:
		said = await press()
		check(not said.is_empty() and not said.begins_with("재료가 부족합니다. 최고급") and not confirming(), "without 아데나 the quote's reason is shown: \"%s\"" % said)
	world.gold = maxi(gold, cost)
	window.refresh()
	await frames()
	said = await press()
	check(confirming(), "with everything held the confirmation opens: \"%s\"" % said)
	FLAGS.release_screens_preview = true
	box().dismiss()
	await asked()
	await pages()
	FLAGS.release_screens_preview = false

func box() -> Control: return hud.get_node("Root").get_node_or_null("TwilightConfirmation")
func text_of(dialog: Control) -> String: return str(dialog._body_label.original_options.text)

func supply(key: String, times: int) -> void:
	var recipe: Dictionary = world.crafting.recipes[key]
	var rows: Array = recipe.materials.filter(func(row: Dictionary) -> bool: return not row.get("wallet", false))
	for slot: Dictionary in recipe.get("material_slots", []): rows.append(slot.candidates[0])
	for row: Dictionary in rows: check(INV.commit(world, [{"item_class_id":int(row.source_id), "amount":int(row.quantity) * times, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "%s is held" % row.item)
	world._sync_item_instances()

## The boxes of the phone's screens: 오리하루콘 단검 (5,000,000), two of them,
## and 정상의 증표, which can fail.
func asked() -> void:
	world.level = 85
	for row: Array in [["patch523:772", 1, 5000000], ["patch523:772", 2, 10000000], ["patch523:153224", 1, 500000]]:
		supply(row[0], row[1])
		world.gold = 23456789
		window.select_recipe(row[0])
		if row[1] > 1: window._add_count(row[1] - 1)
		await frames()
		await press()
		var dialog: Control = box()
		if not check(dialog != null and world.gold == 23456789, "%s x%d asks first" % [row[0], row[1]]): continue
		var lines: PackedStringArray = text_of(dialog).split("\n")
		var at: int = lines.find("아데나 소모: " + CRAFT.UI.money_text(row[2]))
		check(at > 0 and lines[at + 1] == "제작 뒤 남는 아데나: " + CRAFT.UI.money_text(23456789 - row[2]) and dialog._pages.size() == 1, "%s x%d: the cost and the rest: %s" % [row[0], row[1], lines])
		if row[0] == "patch523:153224": check("제작 성공 확률은 11% 입니다." in lines and "실패하면 재료와 아데나가 사라집니다." in lines, "its chance and its failure on one page: %s" % [lines])
		await shot(str(row[0]).get_slice(":", 1) + "x%d" % row[1])
		# AUTO earns behind the box, then something is bought.
		world.gold += 1234
		await frames(2)
		check(text_of(dialog).contains("제작 뒤 남는 아데나: " + CRAFT.UI.money_text(23456789 + 1234 - row[2])), "the line follows the wallet: " + text_of(dialog))
		world.gold = row[2] - 1
		await frames(2)
		check(text_of(dialog).contains("아데나가 부족합니다.") and not text_of(dialog).contains("남는 아데나"), "and says when it is too little: " + text_of(dialog))
		dialog._accept()
		await frames()
		check(world.gold == row[2] - 1 and not confirming(), "then nothing is made")
		world.gold = 23456789
		await press()
		dialog = box()
		if not check(dialog != null, "asked again"): continue
		dialog._accept()
		check(world.gold == 23456789 - row[2], "the wallet has what the box said: %d" % world.gold)
		for i: int in 900:
			if not window.progress_active(): break
			await process_frame
		hud.original_main_ui_controller.close_feature_windows()
		await frames()

## Every recipe that can fail says so on the first page of its box.
func pages() -> void:
	supply("patch523:153224", 1)
	world.gold = 23456789
	window.select_recipe("patch523:153224")
	await frames()
	await press()
	var dialog: Control = box()
	if not check(dialog != null, "a box to lay the texts out in"): return
	var late: Array = []
	var failing: int = 0
	for key: String in world.crafting.recipes:
		var recipe: Dictionary = world.crafting.recipes[key]
		var failure: Dictionary = recipe.get("missing_failure_policy", {})
		if failure.is_empty(): continue
		failing += 1
		var first: String = CRAFT.craft_question(recipe, key, 50) + CRAFT.success_text(recipe) + "\n" + CRAFT.failure_text(failure.consume_materials_on_failure, failure.consume_fee_on_failure)
		var laid: PackedStringArray = dialog._paged(first + "\n" + "다른 줄\n".repeat(6))
		if laid.is_empty() or not laid[0].contains("실패하"): late.append(key)
	check(failing >= 7 and late.is_empty(), "%d recipes that can fail: %s" % [failing, late])
	dialog.dismiss()

func shot(name: String) -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			await frames(12)
			root.get_texture().get_image().save_png(argument.trim_prefix("--shots=").path_join(name + ".png"))
