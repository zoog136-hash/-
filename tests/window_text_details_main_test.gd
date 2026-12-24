extends SceneTree
## Release (phone) screens on actual Main with the original pack:
## 작위 승급 심사 drew its clock over "24시간" and gave no reason when the
## powder was short, 지배석 권능 showed "(InvokeOption N)", and the 성물 window
## called its register button "변신 등록".
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const STONE := 323713
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WINDOW_TEXT_FAIL: ", label)
	return ok

func frames(count: int = 6) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		FLAGS.release_screens_preview = true
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames()
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			world.level = 92
			await titles()
			await stones()
			await relics()
		FLAGS.release_screens_preview = false
		world.queue_free()
		await frames()
	print("WINDOW_TEXT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "window texts on actual Main")))
	quit(0 if failures.is_empty() else 1)

func window(id: String, section: String) -> RefCounted:
	hud._close_workspace()
	await frames()
	hud._navigate(section)
	await frames(30)
	var found: RefCounted = hud.original_main_ui_controller._domination_window if id == "domination_stone" else hud.original_main_ui_controller.feature_window(id)
	check(found != null and found.is_open(), section + " opens the original window")
	return found

func titles() -> void:
	var opened: RefCounted = await window("titles", "titles")
	if opened == null: return
	opened._stage_pressed(0)
	await frames(10)
	var clocks: int = 0
	for node: Node in root.find_children("*", "Node2D", true, false):
		if not node.has_meta("source_text"): continue
		var label: Node2D = node.get_meta("source_text")
		if str(label.original_options.text) != "24시간" or not label.is_visible_in_tree(): continue
		for child: Node in label.get_parent().get_children():
			if child == label or not child is Node2D: continue
			clocks += 1
			var left: float = label.source_block().position.x
			check(child.position.x <= left - 8.0, "the clock is left of 24시간: %s, text from %s" % [child.position.x, left])
	evidence["clocks"] = clocks
	check(clocks > 0, "the quest rows show their clock")
	hud.message_label.text = ""
	opened._review("donation")
	await frames()
	evidence["donation"] = str(hud.message_label.text)
	check(str(hud.message_label.text).contains("상급 축복의 가루가 부족합니다 (0/"), "a short donation says what is missing: " + str(hud.message_label.text))

func stones() -> void:
	check(INV.commit(world, [{"item_class_id":STONE, "amount":1, "bless_raw":1, "enchant":0}, {"item_class_id":STONE, "amount":1, "bless_raw":1, "enchant":0}, {"item_class_id":STONE, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"window_text_test"}), "three stones held: " + str(hud.message_label.text))
	var runtime: RefCounted = world.domination_stones
	var held: Array = runtime.bag_stones()
	for index: int in mini(3, held.size()): check(runtime.equip(str(held[index].instance_id), index).get("ok", false), "stone %d worn" % index)
	var opened: RefCounted = await window("domination_stone", "domination_stone")
	if opened == null: return
	hud.message_label.text = ""
	opened._power_probability()
	await frames()
	evidence["power"] = str(hud.message_label.text)
	check(str(hud.message_label.text).contains("발동 확률") and not str(hud.message_label.text).contains("InvokeOption"), "권능 probability without its table name: " + str(hud.message_label.text))

func relics() -> void:
	var labels: Dictionary = {}
	for category: String in ["변신", "마법인형", "성물"]:
		var card: RefCounted = load("res://scripts/ui/original_ui/source_main_change_window.gd").new()
		card._category = category
		labels[category] = card.quick_label()
	evidence["register"] = labels
	check(labels == {"변신":"변신 등록", "마법인형":"인형 등록", "성물":"성물 등록"}, "register button names its own cards: %s" % labels)
